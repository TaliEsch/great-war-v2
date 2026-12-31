-- Isolated campaign-only Heavy Precision recording adapter for route 40:2 (Peronne: Hardecourt)
-- and separate named binding for route 38:1 (Noyon: Pimprez, wide frame, German-held).
-- Pure TEST wiring: never activates visuals by default or alters player builds.
-- Required via MapScripts.V2_TESTHeavyReturn in reversible V2_MarchRules and V2_MarchOrders substitutions.
---@class V2HeavyTarget
---@field region integer
---@field depth integer
---@field frame string
---@field instance string
---@field defender string?
---@field allow_visual_hooks boolean
---@field observe_opening boolean

---@type table<string, V2HeavyTarget>
local TARGETS = {
    hardecourt = {
        region = 40,
        depth = 2,
        frame = 'standard',
        instance = 'V2_PERONNE_D1_HARDECOURT_1916',
        defender = nil,
        allow_visual_hooks = false,
        observe_opening = false,
    },
    pimprez = {
        region = 38,
        depth = 1,
        frame = 'wide',
        instance = 'V2_NOYON_D0_PIMPREZ_1916',
        defender = 'Faction2_Strategic',
        allow_visual_hooks = true,
        observe_opening = true,
    },
}
local VISUAL_HOOK_NAMES = {
    'Scars_Begin',
    'Scars_Apply_Patch',
    'Scars_Apply_Crater',
    'Scars_End',
}
local ALLOWED_FALLBACK_REASONS = {
    bad_wire = true,
    ticket_mismatch = true,
    field_mismatch = true,
    bad_packet = true,
    bad_header = true,
    bad_prefix = true,
    bad_version = true,
    bad_field = true,
    bad_frame = true,
    bad_meta = true,
    bad_checksum = true,
    bad_cells = true,
    bad_counts = true,
    too_large = true,
}
local HEAVY_SPELL = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT'
local ENV_SPELL = 'ENVIRONMENTSPELLOBJECT'
local FILTERED_NON_HEAVY = 'V2_HEAVY_RETURN_FILTERED'
local MAX_TICK_LIMIT = 3600
local MAX_IMPACT_LOGS = 64
local MAX_OBSERVED_CELLS = 12
local MAX_OBSERVED_PLAN = 12
local MAX_TRACKED_SPELLS = 128
local MAX_VM_ID = 4294967295
local DEFAULT_MAX_ROUND = 10000

local function is_finite(n)
    return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

local function is_int_range(n, lo, hi)
    return is_finite(n) and math.floor(n) == n and n >= lo and n <= hi
end

local function resolve_max_round(env)
    if type(env) == 'table' and type(env.rt) == 'table' and type(env.rt.config) == 'table' then
        local mr = env.rt.config.max_round
        if is_int_range(mr, 1, MAX_VM_ID) then
            return mr
        end
    end
    return DEFAULT_MAX_ROUND
end

local function valid_canonical_ticket(val, env)
    if type(val) ~= 'string' or #val > 32 then
        return false
    end
    local vm, serial = val:match('^DF_([1-9]%d*)_([1-9]%d*)$')
    if not vm or not serial then
        return false
    end
    return is_int_range(tonumber(vm), 1, MAX_VM_ID)
        and is_int_range(tonumber(serial), 1, resolve_max_round(env))
end

local function emit(link, msg)
    if type(link) == 'table' and type(link.Log) == 'function' then
        pcall(link.Log, 'INFO', 'HEAVY_RETURN ' .. msg)
    end
end

local function fail_ticket(obs)
    obs.ticket_state = 'invalid'
    obs.peeked_ticket = nil
    return nil
end

local function inspect_ticket(link, obs, env)
    if obs.ticket_state == 'invalid' then
        return nil
    end
    if type(link) ~= 'table' or type(link.KV_Get) ~= 'function' then
        return fail_ticket(obs)
    end
    local ok_g, val, err = pcall(link.KV_Get, 'df.in')
    if not ok_g or err ~= nil then
        return fail_ticket(obs)
    end
    if val ~= nil then
        if not valid_canonical_ticket(val, env) then
            return fail_ticket(obs)
        end
        if obs.ticket_state == 'valid' and val ~= obs.peeked_ticket then
            return fail_ticket(obs)
        end
        obs.ticket_state = 'valid'
        obs.peeked_ticket = val
        return val
    end
    if obs.ticket_state == 'valid' and valid_canonical_ticket(obs.peeked_ticket, env) then
        return obs.peeked_ticket
    end
    return nil
end

local function has_scars_env(env, frame_name)
    if type(env) ~= 'table' or type(env.scars) ~= 'table' then
        return false
    end
    if type(env.scarsData) ~= 'table' or type(env.scars_rt) ~= 'table' then
        return false
    end
    local frames = env.scarsData.frames
    return type(frames) == 'table' and type(frames[frame_name]) == 'table'
end

local function site_matches_target(depth_data, route, target)
    local site_key = route.sites[target.depth]
    local sites = depth_data.sites
    if type(sites) ~= 'table' or type(site_key) ~= 'string' then
        return false
    end
    local site = sites[site_key]
    if type(site) ~= 'table' or site.instance ~= target.instance then
        return false
    end
    return site.early == nil and site.parent == nil and site.stock ~= true
end

local function check_route_target(env, target)
    if not has_scars_env(env, target.frame) then
        return false
    end
    local depth_data = env.depthData
    if type(depth_data) ~= 'table' or type(depth_data.routes) ~= 'table' then
        return false
    end
    local route = depth_data.routes[target.region]
    if type(route) ~= 'table' or route.frame ~= target.frame or type(route.sites) ~= 'table' then
        return false
    end
    if target.defender ~= nil and route.defender ~= target.defender then
        return false
    end
    return site_matches_target(depth_data, route, target)
end

local function field_holder_matches(field, target)
    if target.defender == nil then
        return true
    end
    if field.defender ~= target.defender then
        return false
    end
    return field.holder == nil or field.holder == target.defender
end

local function check_located_field(field, target)
    if type(field) ~= 'table' then
        return false
    end
    return field.ordinary == true
        and field.region == target.region
        and field.depth == target.depth
        and field.instance == target.instance
        and field.frame == target.frame
        and field.early == nil
        and field_holder_matches(field, target)
end

local function is_campaign_fresh(spec)
    if type(spec.is_load) ~= 'function' then
        return false
    end
    local ok_l, loaded = pcall(spec.is_load)
    if not ok_l or loaded ~= false then
        return false
    end
    if type(PG) ~= 'table' or (PG.IsLoad ~= false and PG.IsLoad ~= nil) then
        return false
    end
    if type(Get_Is_Campaign) ~= 'function' then
        return false
    end
    local ok_c, camp = pcall(Get_Is_Campaign)
    return ok_c and camp == true
end

local function filter_spell_type(tname, obj, scars_rt, obs)
    if type(tname) ~= 'string' or #tname == 0 then
        return tname
    end
    local upper = tname:upper()
    if upper == HEAVY_SPELL then
        obs.tick_heavy[#obs.tick_heavy + 1] = obj
        return tname
    end
    if upper == ENV_SPELL then
        obs.tick_env_seen = obs.tick_env_seen + 1
        return tname
    end
    local cls = scars_rt.classify_spell_type(upper)
    if cls == 'ground' then
        obs.tick_filtered_ground = obs.tick_filtered_ground + 1
        return FILTERED_NON_HEAVY
    end
    if cls == 'ignore' then
        obs.tick_ignored_seen = obs.tick_ignored_seen + 1
    end
    return tname
end

local function build_heavy_game(game, scars_rt, obs)
    if type(game) ~= 'table' then
        return game
    end
    local view = {}
    for k, v in pairs(game) do
        view[k] = v
    end
    local real_type = game.Get_Object_Type_Name
    if type(real_type) == 'function' then
        function view.Get_Object_Type_Name(obj)
            return filter_spell_type(real_type(obj), obj, scars_rt, obs)
        end
    end
    return view
end

local function read_one_heavy(game, obj)
    local ok_id, oid = pcall(game.Get_Object_ID, obj)
    local ok_x, x = pcall(game.Get_Object_X, obj)
    local ok_y, y = pcall(game.Get_Object_Y, obj)
    if not (ok_id and ok_x and ok_y and is_finite(oid) and is_finite(x) and is_finite(y)) then
        return nil
    end
    local id = math.floor(oid)
    if id ~= oid then
        return nil
    end
    return id, math.floor(x + 0.5), math.floor(y + 0.5)
end

local function read_heavy_positions(game, objs)
    local out = {}
    local count = 0
    if type(game) ~= 'table' then
        return out
    end
    for i = 1, #objs do
        local id, rx, ry = read_one_heavy(game, objs[i])
        if id ~= nil and out[id] == nil and count < MAX_TRACKED_SPELLS then
            out[id] = { x = rx, y = ry }
            count = count + 1
        end
    end
    return out
end

local function classify_heavy_tick(obs, next_live)
    local dips, fresh = 0, 0
    for oid, pos in pairs(next_live) do
        local cur = obs.live_heavy[oid]
        if not (cur ~= nil and cur.x == pos.x and cur.y == pos.y) then
            local prev = obs.prev_heavy[oid]
            if cur == nil and prev ~= nil and prev.x == pos.x and prev.y == pos.y then
                dips = dips + 1
            else
                fresh = fresh + 1
            end
        end
    end
    return dips, fresh
end

local function reset_tick_scratch(obs)
    obs.tick_heavy = {}
    obs.tick_filtered_ground = 0
    obs.tick_env_seen = 0
    obs.tick_ignored_seen = 0
end

local function record_dip_observation(obs, game, recorded_before, recorded_after, scan_ok)
    local objs = obs.tick_heavy
    local fg = obs.tick_filtered_ground
    local es = obs.tick_env_seen
    local ig = obs.tick_ignored_seen
    reset_tick_scratch(obs)
    if not scan_ok then
        return
    end
    obs.filtered_ground = obs.filtered_ground + fg
    obs.env_seen = obs.env_seen + es
    obs.ignored_seen = obs.ignored_seen + ig
    local next_live = read_heavy_positions(game, objs)
    local dips, fresh = classify_heavy_tick(obs, next_live)
    if dips > 0 then
        obs.dips_seen = obs.dips_seen + dips
        local added = math.max(0, recorded_after - recorded_before)
        local collapsed = math.max(0, math.min(dips, (fresh + dips) - added))
        obs.dips_collapsed = obs.dips_collapsed + collapsed
    end
    local absent = {}
    for oid, pos in pairs(obs.live_heavy) do
        if next_live[oid] == nil then
            absent[oid] = pos
        end
    end
    obs.live_heavy = next_live
    obs.prev_heavy = absent
end

local function resolve_timer_api(spec)
    local api = type(spec.timer_api) == 'table' and spec.timer_api or nil
    local create_t = (api and api.Create_Timer) or Create_Timer
    local start_t = (api and api.Start_Timer) or Start_Timer
    local stop_t = (api and api.Stop_Timer) or Stop_Timer
    return create_t, start_t, stop_t
end

local function make_timers(spec, obs, get_link, run_tick)
    local create_t, start_t, stop_t = resolve_timer_api(spec)
    local active_handle = nil

    local function stop_handle(handle, reason)
        if handle == nil or active_handle ~= handle then
            return
        end
        active_handle = nil
        if type(stop_t) == 'function' then
            pcall(stop_t, handle)
        end
        emit(get_link(), string.format('timer stop reason=%s ticks=%d', tostring(reason or 'stop'), obs.ticks))
    end

    local function start_battle_tick(cb)
        if type(create_t) ~= 'function' or type(start_t) ~= 'function' or type(stop_t) ~= 'function' then
            emit(get_link(), 'timer fail reason=missing_api')
            return nil
        end
        local ok_c, handle = pcall(create_t)
        if not ok_c or handle == nil then
            emit(get_link(), 'timer fail reason=create')
            return nil
        end
        active_handle = handle
        local function on_timer_tick()
            if active_handle ~= handle then
                return
            end
            obs.ticks = obs.ticks + 1
            run_tick(cb)
            if obs.ticks >= MAX_TICK_LIMIT then
                stop_handle(handle, 'limit')
            end
        end
        local ok_s = pcall(start_t, handle, true, 1, on_timer_tick)
        if not ok_s then
            active_handle = nil
            pcall(stop_t, handle)
            emit(get_link(), 'timer fail reason=start')
            return nil
        end
        emit(get_link(), 'timer start period=1')
        return handle
    end

    return {
        start_battle_tick = start_battle_tick,
        stop = function(handle)
            stop_handle(handle, obs.stop_reason)
        end,
    }
end

local function scanner_counts(st)
    local sc = (type(st) == 'table' and type(st.scanner) == 'table') and st.scanner or {}
    return {
        scans = sc.scans or 0,
        recorded = sc.recorded or 0,
        failed = sc.failed_reads or 0,
        truncated = sc.truncated_ticks or 0,
        airburst = sc.airburst_ignored or 0,
    }
end

local function read_snapshot(opened)
    if type(opened) ~= 'table' or type(opened.snapshot) ~= 'function' then
        return nil, false
    end
    local ok, snap = pcall(opened.snapshot)
    if ok and type(snap) == 'table' and type(snap.cells) == 'table' then
        return snap, true
    end
    return nil, false
end

local function read_plan(opened)
    if type(opened) ~= 'table' or type(opened.plan) ~= 'function' then
        return nil, false
    end
    local ok, plan = pcall(opened.plan)
    if ok and type(plan) == 'table' then
        return plan, true
    end
    return nil, false
end

local function read_stats(opened)
    if type(opened) ~= 'table' or type(opened.stats) ~= 'function' then
        return nil, false
    end
    local ok, drv_st = pcall(opened.stats)
    if ok and type(drv_st) == 'table' then
        return drv_st, true
    end
    return nil, false
end

local function count_snapshot_cells(snap)
    local cells = type(snap) == 'table' and snap.cells or nil
    if type(cells) ~= 'table' then
        return 0
    end
    local total = 0
    for _ in pairs(cells) do
        total = total + 1
    end
    return total
end

local function as_list(v)
    return type(v) == 'table' and v or {}
end

local function flag_int(v)
    return v == true and 1 or 0
end

local function compare_observed_cells(a, b)
    if a.shell ~= b.shell then
        return a.shell > b.shell
    end
    return a.r < b.r or (a.r == b.r and a.c < b.c)
end

local function collect_sorted_cells(snap)
    local items = {}
    local wood_cells = 0
    local cells = type(snap) == 'table' and snap.cells or nil
    if type(cells) ~= 'table' then
        return items, 0
    end
    for k, cell in pairs(cells) do
        if type(k) == 'string' and type(cell) == 'table' then
            local cs, rs = k:match('^(%d+),(%d+)$')
            local c, r = tonumber(cs), tonumber(rs)
            if c ~= nil and r ~= nil then
                local wood = tonumber(cell.wood) or 0
                if wood > 0 then
                    wood_cells = wood_cells + 1
                end
                items[#items + 1] = {
                    c = c,
                    r = r,
                    shell = tonumber(cell.shell) or 0,
                    wood = wood,
                }
            end
        end
    end
    table.sort(items, compare_observed_cells)
    return items, wood_cells
end

local function format_cell_token(item)
    if item.wood > 0 then
        return string.format('%d,%d:%d/w%d', item.c, item.r, item.shell, item.wood)
    end
    return string.format('%d,%d:%d', item.c, item.r, item.shell)
end

local function emit_cell_list(link, tag, items, ticket)
    local total = #items
    local shown = math.min(total, MAX_OBSERVED_CELLS)
    local parts = {}
    for i = 1, shown do
        parts[i] = format_cell_token(items[i])
    end
    emit(
        link,
        string.format(
            '%s total=%d shown=%d omitted=%d ticket=%s cells=%s',
            tag,
            total,
            shown,
            total - shown,
            tostring(ticket or 'none'),
            shown > 0 and table.concat(parts, ' ') or 'none'
        )
    )
end

local function emit_plan_kind(link, kind, list, ticket)
    local entries = as_list(list)
    local total = #entries
    local shown = math.min(total, MAX_OBSERVED_PLAN)
    local parts = {}
    for i = 1, shown do
        local item = entries[i]
        parts[i] = string.format(
            '%d,%d@%.0f,%.0f',
            tonumber(item.c) or -1,
            tonumber(item.r) or -1,
            tonumber(item.x) or 0,
            tonumber(item.y) or 0
        )
    end
    emit(
        link,
        string.format(
            'plan kind=%s total=%d shown=%d omitted=%d ticket=%s items=%s',
            kind,
            total,
            shown,
            total - shown,
            tostring(ticket or 'none'),
            shown > 0 and table.concat(parts, ' ') or 'none'
        )
    )
end

local function plan_lists(plan)
    return as_list(plan.patches), as_list(plan.craters), as_list(plan.woods)
end

local function format_batch_fields(drv_st, stats_ok)
    if not stats_ok or type(drv_st) ~= 'table' then
        return 'na', 'batch=na active=na committed=na sent=na'
    end
    local close_mode = tostring(drv_st.close_mode or 'unknown')
    local batch = string.format(
        'batch=%s active=%d committed=%d sent=%d/%d/%d',
        tostring(drv_st.batch_status or 'unknown'),
        flag_int(drv_st.hook_active),
        flag_int(drv_st.batch_committed),
        drv_st.patches_sent or 0,
        drv_st.craters_sent or 0,
        drv_st.woods_sent or 0
    )
    return close_mode, batch
end

local function emit_unavailable(link, tag, status, ticket)
    emit(link, string.format('%s status=%s ticket=%s', tag, status, tostring(ticket or 'none')))
end

local function emit_plan_observations(link, plan, plan_ok, ticket)
    if not plan_ok or type(plan) ~= 'table' then
        emit_unavailable(link, 'plan', 'unavailable', ticket)
        return
    end
    local patches, craters, woods = plan_lists(plan)
    emit_plan_kind(link, 'patch', patches, ticket)
    emit_plan_kind(link, 'crater', craters, ticket)
    if #woods > 0 then
        emit_plan_kind(link, 'wood', woods, ticket)
    end
end

local function emit_prebegin_observations(link, target, opened, snap, snap_ok, transport, reason, ticket)
    local items, wood_cells = {}, 0
    if snap_ok then
        items, wood_cells = collect_sorted_cells(snap)
    end
    local plan, plan_ok = read_plan(opened)
    local plan_part = 'plan=na'
    if plan_ok and type(plan) == 'table' then
        local patches, craters, woods = plan_lists(plan)
        plan_part = string.format('plan=%d/%d/%d', #patches, #craters, #woods)
    end
    local drv_st, stats_ok = read_stats(opened)
    local close_mode, batch_part = format_batch_fields(drv_st, stats_ok)
    local reason_part = (transport == 'fallback' and reason) and (' reason=' .. reason) or ''
    local retained_part = snap_ok and string.format('retained=%d wood_cells=%d', #items, wood_cells)
        or 'retained=na wood_cells=na'
    emit(
        link,
        string.format(
            'prebegin region=%d depth=%d transport=%s%s close=%s %s %s %s ticket=%s',
            target.region,
            target.depth,
            tostring(transport),
            reason_part,
            close_mode,
            retained_part,
            plan_part,
            batch_part,
            tostring(ticket or 'none')
        )
    )
    if snap_ok then
        emit_cell_list(link, 'retained', items, ticket)
    else
        emit_unavailable(link, 'retained', 'unavailable', ticket)
    end
    emit_plan_observations(link, plan, plan_ok, ticket)
end

local function classify_scars_log(msg, prefix)
    if type(msg) ~= 'string' then
        return nil, nil
    end
    local match_tag = 'Scars match ' .. prefix .. ' '
    if msg:sub(1, #match_tag) == match_tag then
        return 'matched', nil
    end
    if msg == 'Scars fresh ' .. prefix then
        return 'fresh', nil
    end
    local fb_tag = 'Scars fallback ' .. prefix .. ' '
    if msg:sub(1, #fb_tag) == fb_tag then
        local raw_reason = msg:sub(#fb_tag + 1)
        return 'fallback', ALLOWED_FALLBACK_REASONS[raw_reason] and raw_reason or 'other'
    end
    return nil, nil
end

local function open_with_transport_tap(env, host, target)
    if target.observe_opening ~= true or type(env.log) ~= 'function' then
        local opened, err = env.scars_rt.open(env, host)
        return opened, err, 'unknown', nil
    end
    local open_env = {}
    for k, v in pairs(env) do
        open_env[k] = v
    end
    local prefix = tostring(target.region) .. ':' .. tostring(target.depth)
    local active = true
    local transport, reason = 'unknown', nil
    function open_env.log(msg)
        if active then
            local mode, why = classify_scars_log(msg, prefix)
            if mode ~= nil then
                transport, reason = mode, why
            end
        end
        return env.log(msg)
    end
    local opened, err = env.scars_rt.open(open_env, host)
    active = false
    return opened, err, transport, reason
end

local function resolve_impact_cell(env, open_grid, x, y)
    if
        type(open_grid) ~= 'table'
        or type(env.scars) ~= 'table'
        or type(env.scars.world_to_cell) ~= 'function'
    then
        return 'unknown'
    end
    local ok, c, r = pcall(env.scars.world_to_cell, open_grid, x, y, env.scarsData)
    if not ok then
        return 'unknown'
    end
    if c ~= nil and r ~= nil then
        return string.format('%d,%d', c, r)
    end
    return 'out'
end

local function format_impact_line(target, obs, x, y, weight, env, open_grid, ticket)
    local base = string.format(
        'impact n=%d tick=%d x=%.2f y=%.2f w=%.4g',
        obs.impact_logs,
        obs.ticks,
        x,
        y,
        weight
    )
    if target.observe_opening ~= true then
        return base
    end
    return string.format(
        '%s cell=%s ticket=%s',
        base,
        resolve_impact_cell(env, open_grid, x, y),
        tostring(ticket or 'none')
    )
end

local function driver_impacts(drv_st)
    if type(drv_st) ~= 'table' then
        return 0
    end
    return drv_st.impacts or 0
end

local function format_scanner_fields(st, ctrl_ok, use_na)
    if use_na and not ctrl_ok then
        return 'scans=na recorded=na failed=na truncated=na airburst=na'
    end
    local sc = scanner_counts(st)
    return string.format(
        'scans=%d recorded=%d failed=%d truncated=%d airburst=%d',
        sc.scans,
        sc.recorded,
        sc.failed,
        sc.truncated,
        sc.airburst
    )
end

local function opt_count(val, ok, use_na)
    if use_na and not ok then
        return 'na'
    end
    return tostring(val or 0)
end

local function format_close_line(target, obs, close_info, ticket, wrote)
    local use_na = target.observe_opening == true
    local scan_part = format_scanner_fields(close_info.st, close_info.ctrl_ok, use_na)
    local impacts = driver_impacts(close_info.drv_st)
    local line = string.format(
        'close region=%d depth=%d %s filtered_ground=%d env_seen=%d ignored_seen=%d'
            .. ' dips_seen=%d dips_collapsed=%d impacts=%s cells=%s end_written=%d ticket=%s',
        target.region,
        target.depth,
        scan_part,
        obs.filtered_ground,
        obs.env_seen,
        obs.ignored_seen,
        obs.dips_seen,
        obs.dips_collapsed,
        opt_count(impacts, close_info.stats_ok, use_na),
        opt_count(close_info.cells, close_info.snap_ok, use_na),
        flag_int(wrote),
        tostring(ticket or 'none')
    )
    if use_na then
        local omitted_str = opt_count(math.max(0, impacts - obs.impact_logs), close_info.stats_ok, true)
        line = string.format('%s impact_logged=%d impact_omitted=%s', line, obs.impact_logs, omitted_str)
    end
    return line
end

local function emit_close_observations(target, obs, get_ctrl, opened, link, ticket, wrote)
    local ctrl = get_ctrl()
    local ok_st, st = pcall(function()
        return ctrl and ctrl.stats() or nil
    end)
    local ctrl_ok = ok_st and type(st) == 'table' and type(st.scanner) == 'table'
    local drv_st, stats_ok = read_stats(opened)
    local close_snap, snap_ok = read_snapshot(opened)
    local close_info = {
        st = ctrl_ok and st or nil,
        ctrl_ok = ctrl_ok,
        drv_st = drv_st,
        stats_ok = stats_ok,
        snap_ok = snap_ok,
        cells = snap_ok and count_snapshot_cells(close_snap) or 0,
    }
    emit(link, format_close_line(target, obs, close_info, ticket, wrote))
    if target.observe_opening == true then
        if snap_ok then
            local close_items = collect_sorted_cells(close_snap)
            emit_cell_list(link, 'close_cells', close_items, ticket)
        else
            emit_unavailable(link, 'close_cells', 'unavailable', ticket)
        end
    end
end

local function wrap_open(target, obs, get_ctrl)
    return function(env, host)
        local opened, err, transport, reason = open_with_transport_tap(env, host, target)
        if not opened then
            return nil, err
        end
        obs.link = host.link
        obs.ticket = host.ticket
        local open_snap, open_snap_ok = nil, false
        if target.observe_opening == true then
            open_snap, open_snap_ok = read_snapshot(opened)
        end
        emit(
            host.link,
            string.format(
                'open region=%d depth=%d instance=%s frame=%s route_frame=%s early=nil ticket=%s',
                host.field.region,
                host.field.depth,
                host.field.instance,
                host.field.frame,
                env.depthData.routes[target.region].frame,
                tostring(host.ticket)
            )
        )
        if target.observe_opening == true then
            local ok_pre = pcall(
                emit_prebegin_observations,
                host.link,
                target,
                opened,
                open_snap,
                open_snap_ok,
                transport,
                reason,
                host.ticket
            )
            if not ok_pre then
                emit_unavailable(host.link, 'prebegin', 'observer_error', host.ticket)
            end
        end
        local real_impact = opened.on_impact
        function opened.on_impact(x, y, weight, in_wood)
            local ok = real_impact(x, y, weight, in_wood)
            if ok == true and obs.impact_logs < MAX_IMPACT_LOGS then
                obs.impact_logs = obs.impact_logs + 1
                pcall(function()
                    emit(host.link, format_impact_line(target, obs, x, y, weight, env, open_snap, host.ticket))
                end)
            end
            return ok
        end
        local real_close = opened.on_close
        function opened.on_close()
            obs.stop_reason = 'close'
            local wrote = real_close()
            if not obs.close_logged then
                obs.close_logged = true
                local ok_cl = pcall(
                    emit_close_observations,
                    target,
                    obs,
                    get_ctrl,
                    opened,
                    host.link,
                    host.ticket,
                    wrote
                )
                if not ok_cl and target.observe_opening == true then
                    emit_unavailable(host.link, 'close_diag', 'observer_error', host.ticket)
                end
            end
            return wrote
        end
        return opened
    end
end

local function new_obs()
    return {
        link = nil,
        ticket = nil,
        ticket_state = 'unseen',
        peeked_ticket = nil,
        last_game = nil,
        ticks = 0,
        impact_logs = 0,
        filtered_ground = 0,
        env_seen = 0,
        ignored_seen = 0,
        dips_seen = 0,
        dips_collapsed = 0,
        tick_heavy = {},
        tick_filtered_ground = 0,
        tick_env_seen = 0,
        tick_ignored_seen = 0,
        live_heavy = {},
        prev_heavy = {},
        stop_reason = 'phase',
        close_logged = false,
    }
end

local function wrap_register_cb(register_fn, obs)
    return function(cb)
        if type(register_fn) ~= 'function' then
            return false, 'ERR_NO_REGISTER'
        end
        if type(cb) ~= 'function' then
            return register_fn(cb)
        end
        return register_fn(function(...)
            obs.stop_reason = 'close'
            return cb(...)
        end)
    end
end

local function read_scanner(ctrl)
    if type(ctrl) ~= 'table' or type(ctrl.stats) ~= 'function' then
        return nil
    end
    local ok, st = pcall(ctrl.stats)
    if not ok or type(st) ~= 'table' or type(st.scanner) ~= 'table' then
        return nil
    end
    return st.scanner
end

local function observe_tick(obs, get_ctrl, tick_fn)
    reset_tick_scratch(obs)
    local ctrl = get_ctrl()
    local before = read_scanner(ctrl)
    local added = tick_fn()
    local after = read_scanner(ctrl)
    if type(before) == 'table' and type(after) == 'table' then
        local scan_ok = after.scans > before.scans
            and after.failed_reads == before.failed_reads
            and after.truncated_ticks == before.truncated_ticks
        record_dip_observation(obs, obs.last_game, before.recorded, after.recorded, scan_ok)
    else
        reset_tick_scratch(obs)
    end
    return added
end

local function resolve_target_field(builder, env, target)
    if type(builder) ~= 'function' then
        return nil
    end
    local ok, field = pcall(function()
        local query = builder(env)
        if type(query) ~= 'function' then
            return nil
        end
        return query()
    end)
    if ok and check_located_field(field, target) then
        return field
    end
    return nil
end

local function has_complete_visual_hooks(hooks)
    if type(hooks) ~= 'table' or hooks.enabled ~= true then
        return false
    end
    for i = 1, #VISUAL_HOOK_NAMES do
        if type(hooks[VISUAL_HOOK_NAMES[i]]) ~= 'function' then
            return false
        end
    end
    return true
end

local function build_target_link(link, target, spec)
    if type(link) ~= 'table' then
        return link
    end
    local view = {}
    for k, v in pairs(link) do
        if type(k) ~= 'string' or k:sub(1, 6) ~= 'Scars_' then
            view[k] = v
        end
    end
    local hooks = spec.visual_hooks
    if target.allow_visual_hooks == true and has_complete_visual_hooks(hooks) then
        for i = 1, #VISUAL_HOOK_NAMES do
            local name = VISUAL_HOOK_NAMES[i]
            view[name] = hooks[name]
        end
    end
    return view
end

local function attach_target(target, spec)
    assert(type(spec) == 'table', 'missing heavy return attach spec')
    local scars_rt = require('V2.V2_Scars')
    local obs = new_obs()
    local inner = nil

    local function get_inner()
        return inner
    end

    local function get_link()
        if obs.link then
            return obs.link
        end
        if type(spec.bridge) == 'function' then
            local ok_b, link = pcall(spec.bridge)
            if ok_b and type(link) == 'table' then
                return link
            end
        end
        return nil
    end

    local function run_observed_tick(tick_fn)
        return observe_tick(obs, get_inner, tick_fn)
    end

    local function gated_locate(env)
        return function()
            if not is_campaign_fresh(spec) or not check_route_target(env, target) then
                return nil
            end
            local link = get_link()
            local live_ticket = inspect_ticket(link, obs, env)
            if not live_ticket then
                return nil
            end
            local field = resolve_target_field(spec.locate, env, target)
            if not field then
                return nil
            end
            obs.link = link
            obs.ticket = live_ticket
            return field
        end
    end

    local function wrapped_bridge()
        if type(spec.bridge) ~= 'function' then
            return nil, nil
        end
        local link, game = spec.bridge()
        local masked = build_target_link(link, target, spec)
        if type(masked) == 'table' then
            obs.link = masked
        end
        obs.last_game = game
        return masked, build_heavy_game(game, scars_rt, obs)
    end

    inner = scars_rt.attach({
        bridge = wrapped_bridge,
        env = spec.env,
        locate = gated_locate,
        frame = target.frame,
        ticket = function()
            if not is_campaign_fresh(spec) then
                return nil
            end
            return inspect_ticket(get_link(), obs, nil)
        end,
        is_load = spec.is_load,
        register_cache = wrap_register_cb(spec.register_cache, obs),
        open = wrap_open(target, obs, get_inner),
        timers = make_timers(spec, obs, get_link, run_observed_tick),
    })

    local ctrl = {}

    function ctrl.peek()
        if not is_campaign_fresh(spec) then
            return nil
        end
        local ticket = inspect_ticket(get_link(), obs, nil)
        if not ticket then
            return nil
        end
        return inner.peek()
    end

    function ctrl.on_phase(phase_name, armed)
        obs.stop_reason = 'phase'
        return inner.on_phase(phase_name, armed)
    end

    function ctrl.on_tick()
        return run_observed_tick(inner.on_tick)
    end

    function ctrl.wrap_cache(register_fn)
        return inner.wrap_cache(wrap_register_cb(register_fn, obs))
    end

    function ctrl.on_close()
        obs.stop_reason = 'close'
        return inner.on_close()
    end

    function ctrl.close()
        obs.stop_reason = 'close'
        return inner.close()
    end

    function ctrl.stats()
        local st = inner.stats()
        st.heavy_return = {
            ticks = obs.ticks,
            filtered_ground = obs.filtered_ground,
            env_seen = obs.env_seen,
            ignored_seen = obs.ignored_seen,
            dips_seen = obs.dips_seen,
            dips_collapsed = obs.dips_collapsed,
            impact_logs = obs.impact_logs,
        }
        return st
    end

    return ctrl
end

local function attach(spec)
    return attach_target(TARGETS.hardecourt, spec)
end

local function attach_pimprez(spec)
    return attach_target(TARGETS.pimprez, spec)
end

local function check_scars_modules(scars, scars_data, scars_rt)
    assert(type(scars) == 'table' and scars.id == 'scars', 'invalid scars rule')
    assert(type(scars.record_battle) == 'function', 'missing scars.record_battle')
    assert(type(scars_data) == 'table' and scars_data.version == 1, 'invalid scarsData')
    assert(
        type(scars_data.frames) == 'table'
            and type(scars_data.frames.standard) == 'table'
            and type(scars_data.frames.wide) == 'table',
        'missing standard or wide scarsData frame'
    )
    assert(type(scars_rt) == 'table' and scars_rt.module == 'V2_Scars', 'invalid V2_Scars runtime')
    assert(
        type(scars_rt.attach) == 'function'
            and type(scars_rt.standing_resume) == 'function'
            and type(scars_rt.standing_publish) == 'function',
        'missing V2_Scars entrypoints'
    )
end

local function install(env)
    assert(type(env) == 'table' and type(env.log) == 'function', 'invalid MarchRules env')
    local scars = require('V2.Mechanics.scars')
    local scars_data = require('V2.Mechanics.scarsData')
    local scars_rt = require('V2.V2_Scars')
    check_scars_modules(scars, scars_data, scars_rt)
    env.scars = scars
    env.scarsData = scars_data
    env.scars_rt = scars_rt
    return env
end

return {
    install = install,
    attach = attach,
    attach_pimprez = attach_pimprez,
}
