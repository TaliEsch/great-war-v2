-- Dependency-injected build-17044257 live API bridge for the Battle Commander fire-support desk.
-- Pure `stds.v2` Lua (zero globals, zero `require`): receives `{ PGGame, PGServer }`, shared
-- `V2_AI_UnitTraits`, and volatile `runtime` handle cache from `V2_BattleCmd_Entry.lua` or tests.
-- Strictly fog-safe (tiles + `IsInBrush` concealment), validates `Is_Object_State_String_Valid`
-- before `Is_Object_In_State`, and emits 1-to-1 execution receipts for `FireSupport.commit_results`.

local M = {
    id = 'support_bridge',
    version = 2,
}

local function safe_valid(g, ref)
    if ref == nil then
        return false
    end
    local ok, v = pcall(g.Is_Object_Valid, ref)
    return ok and v == true
end

local function is_state_name_valid(g, state_name, runtime)
    if type(state_name) ~= 'string' or state_name == '' then
        return false
    end
    local cache = type(runtime) == 'table' and runtime.valid_state_cache or nil
    if cache ~= nil and cache[state_name] ~= nil then
        return cache[state_name]
    end
    local valid = true
    if type(g.Is_Object_State_String_Valid) == 'function' then
        local ok, res = pcall(g.Is_Object_State_String_Valid, state_name)
        valid = ok and res == true
    end
    if cache ~= nil then
        cache[state_name] = valid
    end
    return valid
end

local function safe_state(g, ref, state_name, runtime)
    if not safe_valid(g, ref) or not is_state_name_valid(g, state_name, runtime) then
        return false
    end
    local ok, v = pcall(g.Is_Object_In_State, ref, state_name)
    return ok and v == true
end

local function safe_xy(g, ref)
    local okx, x = pcall(g.Get_Object_X, ref)
    local oky, y = pcall(g.Get_Object_Y, ref)
    if okx and oky and type(x) == 'number' and type(y) == 'number' then
        return x, y
    end
    return nil, nil
end

local function safe_id(g, ref)
    local ok, id = pcall(g.Get_Object_ID, ref)
    if ok and id ~= nil then
        return id
    end
    return nil
end

local function safe_type_upper(g, ref)
    local ok, name = pcall(g.Get_Object_Type_Name, ref)
    if ok and type(name) == 'string' then
        return string.upper(name)
    end
    return ''
end

local function safe_attr(g, ref, attr)
    local ok, v = pcall(g.Get_Object_Attribute_Value, ref, attr)
    if ok and tonumber(v) ~= nil then
        return tonumber(v)
    end
    return 0.0
end

local function can_see(s, player_ref, x, y)
    if player_ref == nil or x == nil or y == nil then
        return false
    end
    local ok, vis = pcall(s.Can_See_Position, player_ref, x, y)
    return ok and vis == true
end

local function append_live_refs(g, tbl, runtime, out)
    for _, ref in pairs(tbl) do
        if safe_valid(g, ref) and not safe_state(g, ref, 'Dead', runtime) then
            out[#out + 1] = ref
        end
    end
end

local function drain_object_set(g, oset, runtime)
    local out = {}
    if type(g.ObjectSet_Values) == 'function' then
        local ok_it, it = pcall(g.ObjectSet_Values, oset)
        if ok_it and type(it) == 'function' then
            for ref in it do
                if safe_valid(g, ref) and not safe_state(g, ref, 'Dead', runtime) then
                    out[#out + 1] = ref
                end
            end
            return out
        end
        if ok_it and type(it) == 'table' then
            append_live_refs(g, it, runtime, out)
            return out
        end
    end
    if type(g.ObjectSet_As_Table) == 'function' then
        local ok_t, tbl = pcall(g.ObjectSet_As_Table, oset)
        if ok_t and type(tbl) == 'table' then
            append_live_refs(g, tbl, runtime, out)
        end
    end
    return out
end

local function collect_player_refs(g, player_ref, runtime)
    if not safe_valid(g, player_ref) then
        return {}
    end
    local ok_s, oset = pcall(g.Create_ObjectSet)
    if not ok_s or oset == nil then
        return {}
    end
    pcall(g.Collect_Player_Objects, oset, player_ref)
    return drain_object_set(g, oset, runtime)
end

function M.new_runtime()
    return {
        refs_by_id = {},
        trait_cache = {},
        valid_state_cache = {},
        enemy_air = {},
        acoustic_queue = {},
        watched_enemy_arty = {},
        prev_pos = {},
        enemy_prev_pos = {},
        opening_supply = nil,
    }
end

function M.detect_air_role(type_u)
    if string.find(type_u, 'BALLOON_BUST', 1, true) then
        return 'BALLOON_BUSTING'
    end
    if string.find(type_u, 'AIR_SUPERIORITY', 1, true) or string.find(type_u, 'FIGHTER', 1, true) then
        return 'AIR_SUPERIORITY'
    end
    if string.find(type_u, 'RECON', 1, true) then
        return 'RECON'
    end
    if string.find(type_u, 'BOMBING', 1, true) or string.find(type_u, 'BOMBER', 1, true) then
        return 'BOMBING_RUN'
    end
    if string.find(type_u, 'HARASS', 1, true) then
        return 'HARASSMENT'
    end
    return 'UNKNOWN'
end

local function is_light_artillery_name(tu)
    return string.find(tu, 'LIGHT', 1, true) ~= nil
        or string.find(tu, '_75', 1, true) ~= nil
        or string.find(tu, '75MM', 1, true) ~= nil
        or string.find(tu, '77MM', 1, true) ~= nil
        or string.find(tu, '18PDR', 1, true) ~= nil
        or string.find(tu, 'FK96', 1, true) ~= nil
        or string.find(tu, 'FIELD_GUN', 1, true) ~= nil
end

local function resolve_company_profile(g, ref, tu, unit_traits, aidata, runtime)
    if type(unit_traits) == 'table' and type(unit_traits.get_profile) == 'function' then
        local ok, prof = pcall(unit_traits.get_profile, g, aidata, ref, runtime.trait_cache)
        if ok and type(prof) == 'table' then
            return prof
        end
    end
    if safe_state(g, ref, 'AR_TYPE_ARTILLERY_LIGHT', runtime) then
        return { role = 'artillery', tags = { light_arty = true } }
    end
    if safe_state(g, ref, 'AR_TYPE_ARTILLERY_HEAVY', runtime) then
        return { role = 'artillery', tags = { heavy_arty = true } }
    end
    if
        safe_state(g, ref, 'AR_TYPE_AIRCRAFT', runtime)
        or safe_state(g, ref, 'AirPatrolCompany', runtime)
        or safe_state(g, ref, 'ScoreTrackAircraft', runtime)
    then
        return { role = 'support', tags = { aircraft = true } }
    end
    if string.find(tu, 'ARTY', 1, true) or string.find(tu, 'ARTILLERY', 1, true) then
        return { role = 'artillery', tags = {} }
    end
    if string.find(tu, 'TANK', 1, true) then
        return { role = 'tank', tags = {} }
    end
    if M.detect_air_role(tu) ~= 'UNKNOWN' or string.find(tu, 'AIRCRAFT', 1, true) then
        return { role = 'support', tags = { aircraft = true } }
    end
    return { role = 'infantry', tags = {} }
end

local function battery_class_from_profile(tu, prof)
    if string.find(tu, 'SIEGE', 1, true) ~= nil then
        return 'siege'
    end
    local tags = type(prof.tags) == 'table' and prof.tags or {}
    if tags.light_arty == true then
        return 'light'
    end
    if tags.heavy_arty == true then
        return 'heavy'
    end
    return is_light_artillery_name(tu) and 'light' or 'heavy'
end

-- Ground companies move at ~150-200 u/s; speeds above 1000 u/s discard recycled-ID/teleport spikes from FF projection.
local MAX_GROUND_SPEED_U_S = 1000.0

local function bind_runtime_ref(runtime, oid, ref)
    local prev = runtime.refs_by_id[oid]
    if prev ~= nil and prev ~= ref then
        runtime.trait_cache[oid] = nil
        runtime.watched_enemy_arty[oid] = nil
        runtime.prev_pos[oid] = nil
        if type(runtime.enemy_prev_pos) == 'table' then
            runtime.enemy_prev_pos[oid] = nil
        end
    end
    runtime.refs_by_id[oid] = ref
end

local function record_own_company(g, ref, oid, role, x, y, now, dt, runtime, out)
    local ok_tr, tr_ref = pcall(g.Get_Trench_Occupied_By_Company, ref)
    local trenched = ok_tr and tr_ref ~= nil and safe_valid(g, tr_ref)
    local prev = runtime.prev_pos[oid]
    local vx, vy = 0.0, 0.0
    if prev and prev.ref == ref and dt > 0.1 then
        local dvx = (x - prev.x) / dt
        local dvy = (y - prev.y) / dt
        if (dvx * dvx + dvy * dvy) <= (MAX_GROUND_SPEED_U_S * MAX_GROUND_SPEED_U_S) then
            vx, vy = dvx, dvy
        end
    end
    runtime.prev_pos[oid] = { x = x, y = y, t = now, ref = ref }
    out.live_own_cos[oid] = true
    out.friendlies[#out.friendlies + 1] = {
        id = oid,
        x = x,
        y = y,
        vx = vx,
        vy = vy,
        alive = true,
        trenched = trenched,
        is_tank = role == 'tank',
        suppressed = safe_state(g, ref, 'UnderSuppression', runtime),
    }
    out.observers[#out.observers + 1] = { id = oid, x = x, y = y, alive = true, vision_radius = 3200.0 }
end

local function is_deployable_balloon_type(tu)
    if string.find(tu, 'OBSERVATION_BALLOON', 1, true) == nil then
        return false
    end
    return string.find(tu, 'SPUR', 1, true) == nil
        and string.find(tu, 'TRUCK', 1, true) == nil
        and string.find(tu, 'BUST', 1, true) == nil
        and string.find(tu, 'PROXY', 1, true) == nil
end

local function append_siege_caster(g, ref, oid, x, y, now, runtime, out)
    local busy = safe_state(g, ref, 'BarrageInProgress', runtime)
        or safe_state(g, ref, 'CombatAbilityInUse', runtime)
    out.guns[#out.guns + 1] = {
        id = oid,
        battery_class = 'siege',
        x = x,
        y = y,
        alive = true,
        busy = busy,
        ready_at = busy and (now + 5.0) or 0.0,
    }
    out.has_siege_gun = true
end

local function is_hq_structure(g, ref, tu, runtime)
    return safe_state(g, ref, 'HeadQuarters', runtime)
        or safe_state(g, ref, 'ScoreTrackCapturePointHQ', runtime)
        or string.find(tu, 'TRENCH_HQ', 1, true) ~= nil
        or string.find(tu, 'COMMAND_TRENCH', 1, true) ~= nil
        or string.find(tu, 'COMMAND_TRNCH', 1, true) ~= nil
        or string.find(tu, '_HQ_', 1, true) ~= nil
end

local function is_cp_structure(g, ref, tu, runtime)
    return safe_state(g, ref, 'ScoreTrackCapturePoint', runtime)
        or safe_state(g, ref, 'BlocksUndermine', runtime)
        or string.find(tu, 'CAPTURE_POINT', 1, true) ~= nil
        or string.find(tu, 'STRATEGIC_LOCATION', 1, true) ~= nil
end

local function classify_own_structure(g, ref, oid, tu, x, y, now, runtime, out)
    if is_hq_structure(g, ref, tu, runtime) then
        out.hq = { id = oid, x = x, y = y }
        if (out.siege_count or 0) > 0 and string.find(tu, 'SPAWN_OBJECT', 1, true) ~= nil then
            append_siege_caster(g, ref, oid, x, y, now, runtime, out)
        end
        return
    end
    if is_cp_structure(g, ref, tu, runtime) then
        out.control_points[#out.control_points + 1] = { id = oid, x = x, y = y }
        return
    end
    if is_deployable_balloon_type(tu) then
        out.balloon = {
            id = oid,
            exists = true,
            alive = true,
            raised = safe_state(g, ref, 'IsDeployed', runtime),
            x = x,
            y = y,
        }
        return
    end
    if string.find(tu, 'ANTIAIR', 1, true) ~= nil or string.find(tu, 'SPUR_AA', 1, true) ~= nil then
        out.friendly_aa[#out.friendly_aa + 1] = {
            id = oid,
            x = x,
            y = y,
            alive = true,
            suppressed = safe_state(g, ref, 'UnderSuppression', runtime),
        }
        return
    end
    -- Build 17044257 casts off-map Siege Artillery from the player's HQ SpawnObject.
    if (out.siege_count or 0) > 0 and string.find(tu, 'SPAWN_OBJECT', 1, true) ~= nil then
        append_siege_caster(g, ref, oid, x, y, now, runtime, out)
    end
end

local function classify_own_asset(g, ref, oid, tu, x, y, now, dt, runtime, opts, out)
    local ok_cls, obj_cls = pcall(g.Get_Object_Classification, ref)
    if not (ok_cls and obj_cls == 'Company') then
        classify_own_structure(g, ref, oid, tu, x, y, now, runtime, out)
        return
    end
    local prof = resolve_company_profile(g, ref, tu, opts.unit_traits, opts.aidata, runtime)
    if prof.role == 'artillery' then
        local busy = safe_state(g, ref, 'BarrageInProgress', runtime)
            or safe_state(g, ref, 'CombatAbilityInUse', runtime)
        local bcls = battery_class_from_profile(tu, prof)
        if bcls == 'siege' then
            out.has_siege_gun = true
        end
        out.guns[#out.guns + 1] = {
            id = oid,
            battery_class = bcls,
            x = x,
            y = y,
            alive = true,
            busy = busy,
            ready_at = busy and (now + 5.0) or 0.0,
        }
    elseif prof.role == 'infantry' or prof.role == 'tank' then
        record_own_company(g, ref, oid, prof.role, x, y, now, dt, runtime, out)
    end
end

local function scan_techs_and_weather(g, player_ref, runtime, cfg)
    local techs, weather = {}, {}
    local tlist = cfg.scan_techs or {}
    for i = 1, #tlist do
        if safe_state(g, player_ref, tlist[i], runtime) then
            techs[tlist[i]] = true
        end
    end
    local wlist = cfg.scan_weather or {}
    for i = 1, #wlist do
        if safe_state(g, player_ref, wlist[i], runtime) then
            weather[wlist[i]] = true
        end
    end
    return techs, weather
end

local function count_air_wings(g, player_ref)
    local total = 0
    local attrs = { 'AircraftWingGermanCount', 'AircraftWingBritishCount', 'AircraftWingFrenchCount' }
    for i = 1, #attrs do
        total = total + math.max(0, math.floor(safe_attr(g, player_ref, attrs[i])))
    end
    return total
end

local function classify_enemy_structure(tu)
    if is_deployable_balloon_type(tu) then
        return 'balloon', true, false
    end
    if string.find(tu, 'MORTAR', 1, true) ~= nil then
        return 'mortar', false, false
    end
    if string.find(tu, 'CANNON', 1, true) ~= nil or string.find(tu, 'AT_GUN', 1, true) ~= nil then
        return 'at_gun', false, string.find(tu, 'FORT', 1, true) ~= nil
    end
    if
        string.find(tu, 'SPUR_MG', 1, true) ~= nil
        or string.find(tu, 'TURRET', 1, true) ~= nil
        or string.find(tu, '_MG_', 1, true) ~= nil
    then
        return 'mg', false, false
    end
    if string.find(tu, 'WIRE', 1, true) ~= nil then
        return 'wire', false, false
    end
    if string.find(tu, 'TRENCH', 1, true) ~= nil or string.find(tu, 'BUNKER', 1, true) ~= nil then
        return 'trench', false, false
    end
    return 'structure', false, false
end

local function classify_enemy_entity(g, ref, tu, opts, runtime)
    local ok_cls, cls = pcall(g.Get_Object_Classification, ref)
    if ok_cls and cls == 'Company' then
        local prof = resolve_company_profile(g, ref, tu, opts.unit_traits, opts.aidata, runtime)
        local tags = type(prof.tags) == 'table' and prof.tags or {}
        if prof.role == 'artillery' then
            return { kind = 'artillery', is_arty = true, is_structure = false }
        end
        if prof.role == 'tank' then
            return { kind = 'tank', is_tank = true, is_structure = false }
        end
        if prof.role == 'support' then
            local is_bal = is_deployable_balloon_type(tu)
            local arole = not is_bal and M.detect_air_role(tu) or nil
            return {
                kind = is_bal and 'balloon' or 'aircraft',
                is_balloon = is_bal,
                is_aircraft = not is_bal and (tags.aircraft == true or arole ~= 'UNKNOWN'),
                air_role = arole,
                is_structure = is_bal,
            }
        end
        return { kind = 'infantry', is_stormtrooper = tags.storm == true, is_structure = false }
    end
    local skind, is_bal, is_fort = classify_enemy_structure(tu)
    return {
        kind = skind,
        is_balloon = is_bal,
        is_fort = is_fort,
        is_structure = true,
    }
end

local function is_concrete_type(tu)
    return string.find(tu, 'CONCRETE', 1, true) ~= nil
        or string.find(tu, 'ADVANCED', 1, true) ~= nil
        or string.find(tu, 'FORT', 1, true) ~= nil
        or string.find(tu, 'BUNKER', 1, true) ~= nil
        or string.find(tu, 'COMMAND_TRENCH', 1, true) ~= nil
        or string.find(tu, 'COMMAND_TRNCH', 1, true) ~= nil
        or string.find(tu, '_HQ_', 1, true) ~= nil
end

local function resolve_trench_tier(tu)
    if is_concrete_type(tu) then
        return 3
    end
    if string.find(tu, 'TRIANGLE_TEST', 1, true) ~= nil or string.find(tu, 'IMPROVED', 1, true) ~= nil then
        return 2
    end
    return 1
end

local WORK_KINDS = { trench = true, mg = true, mortar = true, at_gun = true, wire = true }

local MAX_ENEMY_LEAD_AGE_S = 6.0
local ENGINE_LEAD_SAMPLE_S = 3.0

local function track_enemy_velocity(runtime, oid, ref, x, y, now, dt)
    if type(runtime.enemy_prev_pos) ~= 'table' then
        runtime.enemy_prev_pos = {}
    end
    local prev = runtime.enemy_prev_pos[oid]
    local vx, vy = 0.0, 0.0
    local step_dt = (prev and prev.t ~= nil and now ~= nil) and (now - prev.t) or dt
    if prev and prev.ref == ref and step_dt > 0.1 and step_dt <= MAX_ENEMY_LEAD_AGE_S then
        local dvx = (x - prev.x) / step_dt
        local dvy = (y - prev.y) / step_dt
        if (dvx * dvx + dvy * dvy) <= (MAX_GROUND_SPEED_U_S * MAX_GROUND_SPEED_U_S) then
            vx, vy = dvx, dvy
        end
    end
    runtime.enemy_prev_pos[oid] = { x = x, y = y, vx = vx, vy = vy, t = now, ref = ref }
    return vx, vy
end

local function compute_visible_enemy_lead(s, ref, x, y, vx, vy, is_mobile_open)
    if not is_mobile_open then
        return 0.0, 0.0, false
    end
    if type(s.Find_Target_Company_Lead_Point) == 'function' then
        local ok_l, lx, ly = pcall(s.Find_Target_Company_Lead_Point, ref, ENGINE_LEAD_SAMPLE_S)
        if ok_l and type(lx) == 'number' and type(ly) == 'number' then
            local lvx = (lx - x) / ENGINE_LEAD_SAMPLE_S
            local lvy = (ly - y) / ENGINE_LEAD_SAMPLE_S
            if (lvx * lvx + lvy * lvy) > 25.0 then
                return lvx, lvy, true
            end
            return 0.0, 0.0, false
        end
    end
    if (vx * vx + vy * vy) > 25.0 then
        return vx, vy, true
    end
    return 0.0, 0.0, false
end

local function build_visible_enemy_row(api, ref, oid, x, y, info, concrete, runtime, vx, vy)
    local g, s = api.PGGame, api.PGServer
    local ok_tr, tr_ref = pcall(g.Get_Trench_Occupied_By_Company, ref)
    local trenched = ok_tr and tr_ref ~= nil and safe_valid(g, tr_ref)
    local ok_f, facing = pcall(g.Get_Object_Facing, ref)
    local raised = nil
    if info.is_balloon == true then
        raised = safe_state(g, ref, 'IsDeployed', runtime)
    end
    local mobile_open = not info.is_structure and not info.is_aircraft and not info.is_arty and not trenched
    local lvx, lvy, has_lead = compute_visible_enemy_lead(s, ref, x, y, vx, vy, mobile_open)
    return {
        id = oid,
        x = x,
        y = y,
        vx = vx or 0.0,
        vy = vy or 0.0,
        lead_vx = lvx,
        lead_vy = lvy,
        has_lead = has_lead,
        facing = ok_f and tonumber(facing) or nil,
        visible = true,
        alive = true,
        kind = info.kind,
        is_static = info.is_structure == true,
        is_balloon = info.is_balloon == true,
        raised = raised,
        is_artillery = info.is_arty == true,
        is_tank = info.is_tank == true,
        is_aircraft = info.is_aircraft == true,
        role = info.air_role,
        is_stormtrooper = info.is_stormtrooper == true,
        is_structure = info.is_structure == true,
        is_fort = info.is_fort == true,
        is_concrete = concrete,
        trenched = trenched,
        suppressed = safe_state(g, ref, 'UnderSuppression', runtime),
    }
end

local function maybe_watch_enemy_arty(g, runtime, oid, ref, info, opts)
    if not info.is_arty or type(opts.on_arty_signal) ~= 'function' then
        return
    end
    local watched = runtime.watched_enemy_arty[oid]
    if watched == true then
        runtime.watched_enemy_arty[oid] = ref
        return
    end
    if watched ~= ref then
        runtime.watched_enemy_arty[oid] = ref
        pcall(
            g.Register_Object_Signal,
            ref,
            'ObjectItemAbilityActivated',
            opts.on_arty_signal,
            { gun_id = oid }
        )
    end
end

local function record_enemy_cp_or_hq(g, s, player_ref, ref, oid, tu, x, y, runtime, out)
    if is_cp_structure(g, ref, tu, runtime) then
        out.control_points[#out.control_points + 1] = { id = oid, x = x, y = y }
        return true
    end
    if is_hq_structure(g, ref, tu, runtime) then
        if can_see(s, player_ref, x, y) then
            out.enemy_hq = { id = oid, x = x, y = y }
        end
        return true
    end
    return false
end

local function inspect_one_enemy_ref(api, runtime, player_ref, ref, opts, out)
    local g, s = api.PGGame, api.PGServer
    local oid = safe_id(g, ref)
    local x, y = safe_xy(g, ref)
    if oid == nil or x == nil or y == nil then
        return
    end
    bind_runtime_ref(runtime, oid, ref)
    local tu = safe_type_upper(g, ref)
    if record_enemy_cp_or_hq(g, s, player_ref, ref, oid, tu, x, y, runtime, out) then
        return
    end
    local info = classify_enemy_entity(g, ref, tu, opts, runtime)
    local concrete = is_concrete_type(tu)
    maybe_watch_enemy_arty(g, runtime, oid, ref, info, opts)
    -- Strict fog-of-war: never expose unseen works or brush-concealed companies.
    if not can_see(s, player_ref, x, y) then
        return
    end
    if WORK_KINDS[info.kind] then
        out.revealed_works[#out.revealed_works + 1] = {
            id = oid,
            kind = info.kind,
            x = x,
            y = y,
            is_comm = string.find(tu, 'COMMUNICATION', 1, true) ~= nil,
            trench_tier = (info.kind == 'trench') and resolve_trench_tier(tu) or nil,
            is_concrete = concrete,
            is_fort = info.is_fort == true,
        }
    end
    if not info.is_structure and safe_state(g, ref, 'IsInBrush', runtime) then
        return
    end
    local vx, vy = 0.0, 0.0
    if not info.is_structure then
        vx, vy = track_enemy_velocity(runtime, oid, ref, x, y, opts.now, opts.dt or 1.0)
    end
    local row = build_visible_enemy_row(api, ref, oid, x, y, info, concrete, runtime, vx, vy)
    out.visible_enemies[#out.visible_enemies + 1] = row
    if info.kind == 'at_gun' then
        out.spotted_at_guns[#out.spotted_at_guns + 1] = row
    elseif info.kind == 'mg' then
        out.spotted_mgs[#out.spotted_mgs + 1] = row
    end
end

local function scan_enemy_objects(api, runtime, player_ref, enemy_players, opts)
    local out = {
        visible_enemies = {},
        revealed_works = {},
        spotted_at_guns = {},
        spotted_mgs = {},
        control_points = {},
        enemy_hq = nil,
    }
    for p_idx = 1, #(enemy_players or {}) do
        local refs = collect_player_refs(api.PGGame, enemy_players[p_idx], runtime)
        for i = 1, #refs do
            inspect_one_enemy_ref(api, runtime, player_ref, refs[i], opts, out)
        end
    end
    return out
end

local function drain_live_enemy_air(g, runtime)
    local active, live = {}, {}
    for i = 1, #runtime.enemy_air do
        local rec = runtime.enemy_air[i]
        if rec and safe_valid(g, rec.ref) and not safe_state(g, rec.ref, 'Dead', runtime) then
            local x, y = safe_xy(g, rec.ref)
            if x ~= nil and y ~= nil then
                live[#live + 1] = rec
                active[#active + 1] = { id = rec.id, role = rec.role, x = x, y = y, alive = true }
            end
        end
    end
    runtime.enemy_air = live
    return active
end

local function scan_own_objects(g, runtime, player_ref, now, dt, siege_count, opts)
    local out = {
        guns = {},
        friendlies = {},
        observers = {},
        friendly_aa = {},
        control_points = {},
        hq = nil,
        balloon = nil,
        siege_count = siege_count,
        has_siege_gun = false,
        live_own_cos = {},
    }
    local own_refs = collect_player_refs(g, player_ref, runtime)
    for i = 1, #own_refs do
        local ref = own_refs[i]
        local oid = safe_id(g, ref)
        local x, y = safe_xy(g, ref)
        if oid ~= nil and x ~= nil and y ~= nil then
            bind_runtime_ref(runtime, oid, ref)
            classify_own_asset(g, ref, oid, safe_type_upper(g, ref), x, y, now, dt, runtime, opts, out)
        end
    end
    local spawn_ref = type(opts.aidata) == 'table' and opts.aidata.SpawnObject or nil
    if siege_count > 0 and not out.has_siege_gun and safe_valid(g, spawn_ref) then
        local oid = safe_id(g, spawn_ref)
        local x, y = safe_xy(g, spawn_ref)
        if oid ~= nil and x ~= nil and y ~= nil then
            bind_runtime_ref(runtime, oid, spawn_ref)
            append_siege_caster(g, spawn_ref, oid, x, y, now, runtime, out)
        end
    end
    return out
end

local function prune_dead_runtime_caches(g, runtime, live_own_cos, scanned_enemies)
    for oid in pairs(runtime.prev_pos) do
        if not live_own_cos[oid] then
            runtime.prev_pos[oid] = nil
        end
    end
    for oid, ref in pairs(runtime.refs_by_id) do
        if not safe_valid(g, ref) or safe_state(g, ref, 'Dead', runtime) then
            runtime.refs_by_id[oid] = nil
            runtime.trait_cache[oid] = nil
            runtime.watched_enemy_arty[oid] = nil
        end
    end
    for oid in pairs(runtime.trait_cache) do
        if runtime.refs_by_id[oid] == nil then
            runtime.trait_cache[oid] = nil
        end
    end
    if scanned_enemies then
        for oid in pairs(runtime.watched_enemy_arty) do
            if runtime.refs_by_id[oid] == nil then
                runtime.watched_enemy_arty[oid] = nil
            end
        end
        if type(runtime.enemy_prev_pos) == 'table' then
            for oid in pairs(runtime.enemy_prev_pos) do
                if runtime.refs_by_id[oid] == nil then
                    runtime.enemy_prev_pos[oid] = nil
                end
            end
        end
    end
end

local function merge_lists(a, b)
    local out = {}
    for i = 1, #(a or {}) do
        out[#out + 1] = a[i]
    end
    for i = 1, #(b or {}) do
        out[#out + 1] = b[i]
    end
    return out
end

-- Build fog-strict FireSupportDesk context from live PGGame/PGServer handles (no Get_Object_By_ID).
function M.collect_context(api, runtime, player_ref, enemy_players, opts, cfg)
    local g = api.PGGame
    opts = type(opts) == 'table' and opts or {}
    local now = tonumber(opts.now) or 0.0
    local dt = tonumber(opts.dt) or 1.0
    local ok_c, cur = pcall(g.Get_Player_Currency, player_ref)
    local supply = ok_c and tonumber(cur) or 0.0
    if runtime.opening_supply == nil then
        runtime.opening_supply = supply
    end
    local siege_count = math.max(0, math.floor(safe_attr(g, player_ref, 'ArtilleryCompanySiegeCount')))
    local own_out = scan_own_objects(g, runtime, player_ref, now, dt, siege_count, opts)
    local techs, weather = scan_techs_and_weather(g, player_ref, runtime, cfg)
    local foe_out = scan_enemy_objects(api, runtime, player_ref, enemy_players, opts)
    prune_dead_runtime_caches(g, runtime, own_out.live_own_cos, #(enemy_players or {}) > 0)
    local acoustic_now = runtime.acoustic_queue
    runtime.acoustic_queue = {}
    return {
        now = now,
        in_battle = opts.in_battle ~= false and now > 0.0,
        supply = supply,
        purse_supply = math.max(supply, runtime.opening_supply or supply),
        is_offense = opts.is_offense == true,
        is_assaulting = opts.is_assaulting == true,
        techs = techs,
        weather = weather,
        hq = own_out.hq,
        enemy_hq = foe_out.enemy_hq,
        control_points = merge_lists(own_out.control_points, foe_out.control_points),
        guns = own_out.guns,
        siege_count = siege_count,
        air_wings = count_air_wings(g, player_ref),
        balloon = own_out.balloon,
        enemy_aircraft = drain_live_enemy_air(g, runtime),
        friendly_aa = own_out.friendly_aa,
        friendlies = own_out.friendlies,
        visible_enemies = foe_out.visible_enemies,
        revealed_enemy_works = foe_out.revealed_works,
        spotted_at_guns = foe_out.spotted_at_guns,
        spotted_mgs = foe_out.spotted_mgs,
        observers = own_out.observers,
        acoustic_events = acoustic_now,
        enemy_filter_level = tonumber(opts.enemy_filter_level) or 0,
        requests = opts.requests or {},
        expected_enemy_cos = tonumber(opts.expected_enemy_cos) or 6,
        silent_front_target = opts.silent_front_target,
        intel = opts.intel,
    }
end

local function is_enemy_aircraft(g, obj, tu, unit_traits, aidata, runtime)
    if string.find(tu, 'BALLOON', 1, true) ~= nil and string.find(tu, 'BALLOON_BUST', 1, true) == nil then
        return false
    end
    local ok_cls, cls = pcall(g.Get_Object_Classification, obj)
    if ok_cls and type(cls) == 'string' and cls ~= '' and cls ~= 'Company' then
        return false
    end
    local prof = resolve_company_profile(g, obj, tu, unit_traits, aidata, runtime)
    local tags = type(prof.tags) == 'table' and prof.tags or {}
    return tags.aircraft == true or M.detect_air_role(tu) ~= 'UNKNOWN'
end

-- Zero-upvalue handler body for ServerObjectCreationEvent (reads ev.Object directly; no Get_Object_By_ID).
function M.on_object_created(api, runtime, player_ref, ev, unit_traits, aidata)
    if type(ev) ~= 'table' then
        return false
    end
    local g = api.PGGame
    local obj = ev.Object
    if not safe_valid(g, obj) then
        return false
    end
    local ok_p, owner = pcall(g.Get_Object_Owner_Player, obj)
    if ok_p and owner == player_ref then
        return false
    end
    local tu = safe_type_upper(g, obj)
    if is_enemy_aircraft(g, obj, tu, unit_traits, aidata, runtime) then
        local oid = ev.ObjectID or safe_id(g, obj)
        runtime.enemy_air[#runtime.enemy_air + 1] = {
            id = oid,
            ref = obj,
            role = M.detect_air_role(tu),
        }
        return true
    end
    return false
end

-- Zero-upvalue handler body for ObjectItemAbilityActivated on watched enemy batteries.
function M.on_enemy_arty_fired(api, runtime, player_ref, user_data)
    if type(user_data) ~= 'table' or user_data.gun_id == nil then
        return false
    end
    local ref = runtime.refs_by_id[user_data.gun_id]
    if not safe_valid(api.PGGame, ref) then
        return false
    end
    local x, y = safe_xy(api.PGGame, ref)
    if x == nil or y == nil then
        return false
    end
    runtime.acoustic_queue[#runtime.acoustic_queue + 1] = {
        id = user_data.gun_id,
        x = x,
        y = y,
        visual_confirmed = can_see(api.PGServer, player_ref, x, y),
    }
    return true
end

function M.air_mission_type_name(g, player_ref, role)
    local nation = 'GERMAN'
    local ok_f, fac = pcall(g.Get_Player_Faction, player_ref)
    if ok_f and type(fac) == 'string' and string.find(string.upper(fac), 'FACTION1', 1, true) then
        if safe_attr(g, player_ref, 'AircraftWingBritishCount') > 0 then
            nation = 'BRITISH'
        else
            nation = 'FRENCH'
        end
    end
    return 'COMPANY_AIRCRAFT_' .. nation .. '_' .. tostring(role)
end

local function can_target_xy(s, ref, ability, x, y)
    if type(s.Can_Ability_Target_Position) ~= 'function' then
        return true
    end
    local ok, can = pcall(s.Can_Ability_Target_Position, ref, ability, x, y)
    return ok and can == true
end

local function exec_artillery_cmd(g, s, runtime, c)
    local ref = runtime.refs_by_id[c.gun_id]
    if not safe_valid(g, ref) then
        return false, { kind = 'artillery_fire', ok = false, gun_id = c.gun_id, reason = 'invalid_gun_ref' }
    end
    local aim_x, aim_y, was_led = c.x, c.y, c.led == true
    if not can_target_xy(s, ref, c.ability, aim_x, aim_y) then
        if
            was_led
            and c.base_x ~= nil
            and c.base_y ~= nil
            and can_target_xy(s, ref, c.ability, c.base_x, c.base_y)
        then
            aim_x, aim_y, was_led = c.base_x, c.base_y, false
        else
            return false, { kind = 'artillery_fire', ok = false, gun_id = c.gun_id, reason = 'cannot_target' }
        end
    end
    -- Pass optional 5th facing arg only when needed (rolling barrage).
    local facing = (c.weapon == 'rolling') and (tonumber(c.facing) or 0.0) or nil
    local ok, fired = pcall(s.Use_Ability_Item_With_Target_Position, ref, c.ability, aim_x, aim_y, facing)
    if ok and fired == true then
        return true,
            { kind = 'artillery_fire', ok = true, gun_id = c.gun_id, x = aim_x, y = aim_y, led = was_led }
    end
    return false, { kind = 'artillery_fire', ok = false, gun_id = c.gun_id, reason = 'engine_rejected' }
end

local function exec_balloon_cmd(g, s, runtime, c, cfg)
    local ref = runtime.refs_by_id[c.balloon_id]
    if not safe_valid(g, ref) then
        return false, { kind = 'balloon_toggle', ok = false, reason = 'invalid_balloon_ref' }
    end
    -- Balloon ability is a blind toggle: verify IsDeployed state before invoking and check boolean return!
    local currently_up = safe_state(g, ref, 'IsDeployed', runtime)
    if currently_up == (c.target_raised == true) then
        return false, { kind = 'balloon_toggle', ok = false, reason = 'already_in_target_state' }
    end
    local ok, toggled = pcall(s.Use_Ability_Item_With_No_Target, ref, cfg.balloon.deploy_ability)
    if ok and toggled == true then
        return true, { kind = 'balloon_toggle', ok = true, raised = c.target_raised }
    end
    return false, { kind = 'balloon_toggle', ok = false, reason = 'engine_rejected' }
end

local function exec_air_cmd(g, s, player_ref, c)
    if not safe_valid(g, player_ref) or type(s.Create_Reinforcement) ~= 'function' then
        return false, { kind = 'air_mission', ok = false, reason = 'missing_api_or_player' }
    end
    local mname = M.air_mission_type_name(g, player_ref, c.role)
    local fail_reason = {}
    local ok, obj = pcall(s.Create_Reinforcement, player_ref, mname, c.x, c.y, nil, fail_reason)
    if ok and obj ~= nil then
        return true, { kind = 'air_mission', ok = true, mission = mname }
    end
    return false, { kind = 'air_mission', ok = false, mission = mname, fail_reason = fail_reason[0] }
end

local function exec_undermine_cmd(api, g, s, player_ref, c)
    local pbm = type(api) == 'table' and api.PreBattleManager or nil
    if not safe_valid(g, player_ref) or type(pbm) ~= 'table' or type(pbm.SpawnAsset) ~= 'function' then
        return false, { kind = 'undermine_moab', ok = false, trench_id = c.trench_id, reason = 'missing_api' }
    end
    if not can_see(s, player_ref, c.x, c.y) then
        return false, { kind = 'undermine_moab', ok = false, trench_id = c.trench_id, reason = 'fog_unseen' }
    end
    local obj_type = tostring(c.object_type or 'UNDERMINE_MOAB_00')
    if type(g.Can_Player_Build_Structure) == 'function' then
        local ok_b, can_build = pcall(g.Can_Player_Build_Structure, player_ref, obj_type)
        if ok_b and can_build == false then
            return false,
                { kind = 'undermine_moab', ok = false, trench_id = c.trench_id, reason = 'cannot_build' }
        end
    end
    local asset = {
        ObjectType = obj_type,
        Position = { X = c.x, Y = c.y },
        Facing = 0,
    }
    local ok, obj = pcall(pbm.SpawnAsset, pbm, player_ref, asset, false)
    if ok and obj ~= nil then
        return true, { kind = 'undermine_moab', ok = true, trench_id = c.trench_id, object_type = obj_type }
    end
    return false, { kind = 'undermine_moab', ok = false, trench_id = c.trench_id, reason = 'engine_rejected' }
end

-- Execute FireSupportDesk commands against verified build-17044257 PGServer/PreBattleManager APIs,
-- returning 1-to-1 receipts (`results[i]`) for `FireSupport.commit_results`.
function M.execute_commands(api, runtime, player_ref, cmds, cfg)
    local g, s = api.PGGame, api.PGServer
    local executed, results = 0, {}
    for i = 1, #(cmds or {}) do
        local c = cmds[i]
        local ok, rec = false, { kind = c.kind, ok = false, reason = 'unhandled_kind' }
        if c.kind == 'artillery_fire' then
            ok, rec = exec_artillery_cmd(g, s, runtime, c)
        elseif c.kind == 'balloon_toggle' then
            ok, rec = exec_balloon_cmd(g, s, runtime, c, cfg)
        elseif c.kind == 'air_mission' then
            ok, rec = exec_air_cmd(g, s, player_ref, c)
        elseif c.kind == 'undermine_moab' then
            ok, rec = exec_undermine_cmd(api, g, s, player_ref, c)
        end
        if ok then
            executed = executed + 1
        end
        rec.cmd_index = i
        results[i] = rec
    end
    return executed, results, executed > 0
end

-- Execute pre-battle bombardment strictly before battle starts; mines remain disabled.
function M.execute_prebattle(api, player_ref, plan, game_phase)
    if type(plan) ~= 'table' or game_phase == 'GAME_PHASE_TACTICAL_BATTLE' then
        return false, 'battle_already_started_or_nil_plan'
    end
    local bomb = plan.bombardment
    if type(bomb) == 'table' and (tonumber(bomb.days) or 0) > 0 then
        local s = api.PGServer
        if safe_valid(api.PGGame, player_ref) and type(s.Queue_Pre_Battle_Artillery_Event) == 'function' then
            local ok = pcall(s.Queue_Pre_Battle_Artillery_Event, player_ref, bomb.days)
            if ok then
                return true, 'prebattle_bombardment_queued'
            end
        end
    end
    return false, 'no_prebattle_bombardment'
end

return M
