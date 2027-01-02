-- Dependency-injected build-17044257 live API bridge for the Battle Commander fire-support desk.
-- Pure `stds.v2` Lua (zero globals, zero `require`): receives `{ PGGame, PGServer }` and volatile
-- `runtime` handle cache from `V2_BattleCmd_Entry.lua` (or build-17044257 contract tests).
-- Exact same source runs in the real game, offline simulator, and calling-convention tests.

local M = {
    id = 'support_bridge',
    version = 1,
}

local function safe_valid(g, ref)
    if ref == nil then
        return false
    end
    local ok, v = pcall(g.Is_Object_Valid, ref)
    return ok and v == true
end

local function safe_state(g, ref, state_name)
    if not safe_valid(g, ref) then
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

local function append_live_refs(g, tbl, out)
    for _, ref in pairs(tbl) do
        if safe_valid(g, ref) and not safe_state(g, ref, 'Dead') then
            out[#out + 1] = ref
        end
    end
end

local function drain_object_set(g, oset)
    local out = {}
    if type(g.ObjectSet_Values) == 'function' then
        local ok_it, it = pcall(g.ObjectSet_Values, oset)
        if ok_it and type(it) == 'function' then
            for ref in it do
                if safe_valid(g, ref) and not safe_state(g, ref, 'Dead') then
                    out[#out + 1] = ref
                end
            end
            return out
        end
        if ok_it and type(it) == 'table' then
            append_live_refs(g, it, out)
            return out
        end
    end
    if type(g.ObjectSet_As_Table) == 'function' then
        local ok_t, tbl = pcall(g.ObjectSet_As_Table, oset)
        if ok_t and type(tbl) == 'table' then
            append_live_refs(g, tbl, out)
        end
    end
    return out
end

local function collect_player_refs(g, player_ref)
    if not safe_valid(g, player_ref) then
        return {}
    end
    local ok_s, oset = pcall(g.Create_ObjectSet)
    if not ok_s or oset == nil then
        return {}
    end
    pcall(g.Collect_Player_Objects, oset, player_ref)
    return drain_object_set(g, oset)
end

function M.new_runtime()
    return {
        refs_by_id = {},
        enemy_air = {},
        acoustic_queue = {},
        watched_enemy_arty = {},
        prev_pos = {},
        opening_supply = nil,
    }
end

function M.detect_air_role(type_u)
    if string.find(type_u, 'BALLOON_BUST', 1, true) then
        return 'BALLOON_BUSTING'
    end
    if string.find(type_u, 'AIR_SUPERIORITY', 1, true) then
        return 'AIR_SUPERIORITY'
    end
    if string.find(type_u, 'RECON', 1, true) then
        return 'RECON'
    end
    if string.find(type_u, 'BOMBING', 1, true) then
        return 'BOMBING_RUN'
    end
    if string.find(type_u, 'HARASS', 1, true) then
        return 'HARASSMENT'
    end
    return 'UNKNOWN'
end

local function is_artillery_type(tu)
    return string.find(tu, 'ARTY', 1, true) ~= nil
        or string.find(tu, 'ARTILLERY', 1, true) ~= nil
        or string.find(tu, 'HOWITZER', 1, true) ~= nil
        or string.find(tu, 'FIELD_GUN', 1, true) ~= nil
        or string.find(tu, 'BL60', 1, true) ~= nil
        or string.find(tu, 'FRENCH_75', 1, true) ~= nil
end

local function is_light_artillery(tu)
    return string.find(tu, 'LIGHT', 1, true) ~= nil
        or string.find(tu, 'FRENCH_75', 1, true) ~= nil
        or string.find(tu, '75MM', 1, true) ~= nil
        or string.find(tu, '77MM', 1, true) ~= nil
        or string.find(tu, '18PDR', 1, true) ~= nil
end

local function record_own_company(g, ref, oid, tu, x, y, now, dt, runtime, out)
    local ok_tr, tr_ref = pcall(g.Get_Trench_Occupied_By_Company, ref)
    local trenched = ok_tr and tr_ref ~= nil and safe_valid(g, tr_ref)
    local prev = runtime.prev_pos[oid]
    local vx, vy = 0.0, 0.0
    if prev and dt > 0.1 then
        vx = (x - prev.x) / dt
        vy = (y - prev.y) / dt
    end
    runtime.prev_pos[oid] = { x = x, y = y, t = now }
    out.friendlies[#out.friendlies + 1] = {
        id = oid,
        x = x,
        y = y,
        vx = vx,
        vy = vy,
        alive = true,
        trenched = trenched,
        is_tank = string.find(tu, 'TANK', 1, true) ~= nil,
        suppressed = safe_state(g, ref, 'UnderSuppression'),
    }
    out.observers[#out.observers + 1] = { id = oid, x = x, y = y, alive = true, vision_radius = 3200.0 }
end

local function classify_own_asset(g, ref, oid, tu, x, y, now, dt, runtime, out)
    if string.find(tu, 'BALLOON', 1, true) ~= nil then
        out.balloon = {
            id = oid,
            exists = true,
            alive = true,
            raised = safe_state(g, ref, 'IsDeployed'),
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
            suppressed = safe_state(g, ref, 'UnderSuppression'),
        }
        return
    end
    if is_artillery_type(tu) then
        local busy = safe_state(g, ref, 'BarrageInProgress') or safe_state(g, ref, 'CombatAbilityInUse')
        local cls = string.find(tu, 'SIEGE', 1, true) and 'siege'
            or (is_light_artillery(tu) and 'light' or 'heavy')
        out.guns[#out.guns + 1] = {
            id = oid,
            battery_class = cls,
            x = x,
            y = y,
            alive = true,
            busy = busy,
            ready_at = busy and (now + 5.0) or 0.0,
        }
        return
    end
    local is_air = string.find(tu, 'AIRCRAFT', 1, true) ~= nil
    local ok_cls, obj_cls = pcall(g.Get_Object_Classification, ref)
    if not is_air and ok_cls and obj_cls == 'Company' then
        record_own_company(g, ref, oid, tu, x, y, now, dt, runtime, out)
    end
end

local function scan_techs_and_weather(g, player_ref, cfg)
    local techs, weather = {}, {}
    local tlist = cfg.scan_techs or {}
    for i = 1, #tlist do
        if safe_state(g, player_ref, tlist[i]) then
            techs[tlist[i]] = true
        end
    end
    local wlist = cfg.scan_weather or {}
    for i = 1, #wlist do
        if safe_state(g, player_ref, wlist[i]) then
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

local function classify_enemy_kind(g, ref, tu)
    local is_balloon = string.find(tu, 'BALLOON', 1, true) ~= nil
    local is_arty = is_artillery_type(tu)
    local is_tank = string.find(tu, 'TANK', 1, true) ~= nil
    local is_mg = string.find(tu, 'TURRET', 1, true) ~= nil
        or string.find(tu, 'SPUR_MG', 1, true) ~= nil
        or string.find(tu, 'CANNON', 1, true) ~= nil
    local is_trench = string.find(tu, 'TRENCH', 1, true) ~= nil
    local is_wire = string.find(tu, 'WIRE', 1, true) ~= nil
    local ok_cls, cls = pcall(g.Get_Object_Classification, ref)
    local kind = 'infantry'
    if is_balloon then
        kind = 'balloon'
    elseif is_arty then
        kind = 'artillery'
    elseif is_mg then
        kind = 'mg'
    elseif is_trench then
        kind = 'trench'
    elseif is_wire then
        kind = 'wire'
    elseif is_tank then
        kind = 'tank'
    elseif not (ok_cls and cls == 'Company') then
        kind = 'structure'
    end
    return kind, is_balloon, is_arty, is_tank, is_mg
end

local function is_concrete_type(tu)
    return string.find(tu, 'CONCRETE', 1, true) ~= nil
        or string.find(tu, 'ADVANCED', 1, true) ~= nil
        or string.find(tu, 'FORT', 1, true) ~= nil
end

local REVEALED_WORK_KINDS = { trench = true, mg = true, wire = true }

local function inspect_one_enemy_ref(
    api,
    runtime,
    player_ref,
    ref,
    on_arty_signal,
    visible_enemies,
    revealed_works
)
    local g, s = api.PGGame, api.PGServer
    local oid = safe_id(g, ref)
    local x, y = safe_xy(g, ref)
    if oid == nil or x == nil or y == nil then
        return
    end
    runtime.refs_by_id[oid] = ref
    local tu = safe_type_upper(g, ref)
    local kind, is_bal, is_arty, is_tank, is_mg = classify_enemy_kind(g, ref, tu)
    local concrete = is_concrete_type(tu)
    if is_arty and type(on_arty_signal) == 'function' and not runtime.watched_enemy_arty[oid] then
        runtime.watched_enemy_arty[oid] = true
        pcall(g.Register_Object_Signal, ref, 'ObjectItemAbilityActivated', on_arty_signal, { gun_id = oid })
    end
    if REVEALED_WORK_KINDS[kind] then
        revealed_works[#revealed_works + 1] = {
            id = oid,
            kind = kind,
            x = x,
            y = y,
            is_concrete = concrete,
        }
    end
    if can_see(s, player_ref, x, y) then
        local ok_tr, tr_ref = pcall(g.Get_Trench_Occupied_By_Company, ref)
        visible_enemies[#visible_enemies + 1] = {
            id = oid,
            x = x,
            y = y,
            visible = true,
            alive = true,
            kind = kind,
            is_balloon = is_bal,
            raised = is_bal and safe_state(g, ref, 'IsDeployed') or nil,
            is_artillery = is_arty,
            is_tank = is_tank,
            is_structure = is_mg or REVEALED_WORK_KINDS[kind] == true or is_bal,
            is_concrete = concrete,
            trenched = ok_tr and tr_ref ~= nil and safe_valid(g, tr_ref),
            suppressed = safe_state(g, ref, 'UnderSuppression'),
        }
    end
end

local function scan_enemy_objects(api, runtime, player_ref, enemy_players, on_arty_signal)
    local visible_enemies, revealed_works = {}, {}
    for p_idx = 1, #(enemy_players or {}) do
        local refs = collect_player_refs(api.PGGame, enemy_players[p_idx])
        for i = 1, #refs do
            inspect_one_enemy_ref(
                api,
                runtime,
                player_ref,
                refs[i],
                on_arty_signal,
                visible_enemies,
                revealed_works
            )
        end
    end
    return visible_enemies, revealed_works
end

local function drain_live_enemy_air(g, runtime)
    local active, live = {}, {}
    for i = 1, #runtime.enemy_air do
        local rec = runtime.enemy_air[i]
        if rec and safe_valid(g, rec.ref) and not safe_state(g, rec.ref, 'Dead') then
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

local function scan_own_objects(g, runtime, player_ref, now, dt)
    local out = { guns = {}, friendlies = {}, observers = {}, friendly_aa = {}, balloon = nil }
    local own_refs = collect_player_refs(g, player_ref)
    for i = 1, #own_refs do
        local ref = own_refs[i]
        local oid = safe_id(g, ref)
        local x, y = safe_xy(g, ref)
        if oid ~= nil and x ~= nil and y ~= nil then
            runtime.refs_by_id[oid] = ref
            classify_own_asset(g, ref, oid, safe_type_upper(g, ref), x, y, now, dt, runtime, out)
        end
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
    local own_out = scan_own_objects(g, runtime, player_ref, now, dt)
    local techs, weather = scan_techs_and_weather(g, player_ref, cfg)
    local vis_enemies, rev_works =
        scan_enemy_objects(api, runtime, player_ref, enemy_players, opts.on_arty_signal)
    local acoustic_now = runtime.acoustic_queue
    runtime.acoustic_queue = {}
    return {
        now = now,
        supply = supply,
        purse_supply = math.max(supply, runtime.opening_supply or supply),
        is_offense = opts.is_offense == true,
        is_assaulting = opts.is_assaulting == true,
        techs = techs,
        weather = weather,
        guns = own_out.guns,
        siege_count = math.max(0, math.floor(safe_attr(g, player_ref, 'ArtilleryCompanySiegeCount'))),
        air_wings = count_air_wings(g, player_ref),
        balloon = own_out.balloon,
        enemy_aircraft = drain_live_enemy_air(g, runtime),
        friendly_aa = own_out.friendly_aa,
        friendlies = own_out.friendlies,
        visible_enemies = vis_enemies,
        revealed_enemy_works = rev_works,
        observers = own_out.observers,
        acoustic_events = acoustic_now,
        enemy_filter_level = tonumber(opts.enemy_filter_level) or 0,
        requests = opts.requests or {},
        expected_enemy_cos = tonumber(opts.expected_enemy_cos) or 6,
        silent_front_target = opts.silent_front_target,
    }
end

-- Zero-upvalue handler body for ServerObjectCreationEvent (reads ev.Object directly; no Get_Object_By_ID).
function M.on_object_created(api, runtime, player_ref, ev)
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
    if string.find(tu, 'AIRCRAFT', 1, true) ~= nil then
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

local function exec_artillery_cmd(g, s, runtime, c)
    local ref = runtime.refs_by_id[c.gun_id]
    if not safe_valid(g, ref) then
        return false, nil
    end
    if type(s.Can_Ability_Target_Position) == 'function' then
        local can_ok, can = pcall(s.Can_Ability_Target_Position, ref, c.ability, c.x, c.y)
        if not (can_ok and can == true) then
            return false, nil
        end
    end
    -- Pass optional 5th facing arg only when needed (rolling barrage).
    local facing = (c.weapon == 'rolling') and (tonumber(c.facing) or 0.0) or nil
    local ok, fired = pcall(s.Use_Ability_Item_With_Target_Position, ref, c.ability, c.x, c.y, facing)
    if ok and fired ~= false then
        return true, { kind = 'artillery_fire', ok = true, gun_id = c.gun_id }
    end
    return false, nil
end

local function exec_balloon_cmd(g, s, runtime, c, cfg)
    local ref = runtime.refs_by_id[c.balloon_id]
    if not safe_valid(g, ref) then
        return false, nil
    end
    -- Balloon ability is a blind toggle: verify IsDeployed state before invoking!
    local currently_up = safe_state(g, ref, 'IsDeployed')
    if currently_up == (c.target_raised == true) then
        return false, nil
    end
    local ok = pcall(s.Use_Ability_Item_With_No_Target, ref, cfg.balloon.deploy_ability)
    if ok then
        return true, { kind = 'balloon_toggle', ok = true, raised = c.target_raised }
    end
    return false, nil
end

local function exec_air_cmd(g, s, player_ref, c)
    if not safe_valid(g, player_ref) or type(s.Create_Reinforcement) ~= 'function' then
        return false, nil
    end
    local mname = M.air_mission_type_name(g, player_ref, c.role)
    local fail_reason = {}
    local ok, obj = pcall(s.Create_Reinforcement, player_ref, mname, c.x, c.y, nil, fail_reason)
    if ok and obj ~= nil then
        return true, { kind = 'air_mission', ok = true, mission = mname }
    end
    return false, { kind = 'air_mission', ok = false, mission = mname, fail_reason = fail_reason[0] }
end

-- Execute FireSupportDesk commands against verified build-17044257 PGServer APIs.
function M.execute_commands(api, runtime, player_ref, cmds, cfg)
    local g, s = api.PGGame, api.PGServer
    local executed, results = 0, {}
    for i = 1, #(cmds or {}) do
        local c = cmds[i]
        local ok, rec = false, nil
        if c.kind == 'artillery_fire' then
            ok, rec = exec_artillery_cmd(g, s, runtime, c)
        elseif c.kind == 'balloon_toggle' then
            ok, rec = exec_balloon_cmd(g, s, runtime, c, cfg)
        elseif c.kind == 'air_mission' then
            ok, rec = exec_air_cmd(g, s, player_ref, c)
        end
        if ok then
            executed = executed + 1
        end
        if rec ~= nil then
            results[#results + 1] = rec
        end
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
