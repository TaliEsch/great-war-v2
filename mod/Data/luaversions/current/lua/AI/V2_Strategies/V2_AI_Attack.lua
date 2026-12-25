-- Thin live Stage 2 Enemy Commander tactical attack & passiveness-fix adapter.
-- Zero forked stock files, pure policy (no host globals or top-level require; receives
-- `Defense` helper table via `ctx.defense` or parameter), Fog-of-War honest
-- (`StartsPreviouslyRevealed` works readable in fog; troops and `Turret_*` strictly gated
-- on `PGServer.Can_See_Position == true` and `IsInBrush ~= true`).
-- Emits plain ID/coordinate/boolean snapshots only (zero engine userdata handles in V2/Core state).

local M = {}

local ARTY_FF_CLEARANCE_SQ = 350 * 350

local function obj_pos(game, ref, defense)
    if type(defense) == 'table' and type(defense.target_pos) == 'function' then
        return defense.target_pos(game, ref)
    end
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return nil, nil
    end
    local x, y = game.Get_Object_X(ref), game.Get_Object_Y(ref)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return nil, nil
    end
    return x, y
end

local function company_role(game, data, ref, defense)
    if type(defense) == 'table' and type(defense.classify_company_role) == 'function' then
        return defense.classify_company_role(game, data, ref)
    end
    local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(ref) or ''
    local upper = type(name) == 'string' and string.upper(name) or ''
    if string.find(upper, 'AIRCRAFT', 1, true) or string.find(upper, 'BALLOON', 1, true) then
        return 'support', true
    end
    if string.find(upper, 'TANK', 1, true) and not string.find(upper, 'ANTITANK', 1, true) then
        return 'tank', true
    end
    if string.find(upper, 'ARTILLERY', 1, true) or string.find(upper, 'ARTY', 1, true) then
        return 'artillery', true
    end
    return 'infantry', true
end

local function can_see(server, ai_player, x, y)
    if type(server) ~= 'table' or type(server.Can_See_Position) ~= 'function' or ai_player == nil then
        return false
    end
    local ok, vis = pcall(server.Can_See_Position, ai_player, x, y)
    return ok and vis == true
end

local function in_state(game, ref, state_name)
    if type(game.Is_Object_In_State) ~= 'function' then
        return false
    end
    local ok, res = pcall(game.Is_Object_In_State, ref, state_name)
    return ok and res == true
end

local function flag_set(tbl, id)
    return type(tbl) == 'table' and tbl[id] == true
end

local function is_own_object(game, data, ref)
    if type(data) ~= 'table' or data.AIPlayer == nil or type(game.Get_Object_Owner_Player) ~= 'function' then
        return false
    end
    return game.Get_Object_Owner_Player(ref) == data.AIPlayer
end

local function build_enemy_entry(ctx, ref, id, x, y)
    local rule = ctx.attack_rule
    if type(rule) ~= 'table' or type(rule.classify_object) ~= 'function' then
        return nil
    end
    local game = ctx.game
    if is_own_object(game, ctx.data, ref) then
        return nil
    end
    local type_name = game.Get_Object_Type_Name(ref)
    local kind, revealed = rule.classify_object(type_name)
    if kind == nil then
        return nil
    end
    local dead = in_state(game, ref, 'Dead')
    if dead and not revealed then
        return nil
    end
    local ai_player = type(ctx.data) == 'table' and ctx.data.AIPlayer or nil
    local visible = (not dead) and can_see(ctx.server, ai_player, x, y)
    if not revealed and (not visible or in_state(game, ref, 'IsInBrush')) then
        return nil
    end
    return {
        id = id,
        type_name = type_name,
        x = x,
        y = y,
        visible = visible,
        destroyed = dead,
        scouted = flag_set(ctx.scouted_ids, id),
        suppressed = flag_set(ctx.suppressed_ids, id),
    }
end

local function append_enemy_obj(ctx, ref, seen, out)
    local game = ctx.game
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return
    end
    local id = game.Get_Object_ID(ref)
    if id == nil or seen[id] then
        return
    end
    local x, y = obj_pos(game, ref, ctx.defense)
    if x == nil or y == nil then
        return
    end
    local entry = build_enemy_entry(ctx, ref, id, x, y)
    if entry ~= nil then
        seen[id] = true
        out[#out + 1] = entry
    end
end

local function scan_human_player_objects(ctx, seen, out)
    local game, data = ctx.game, ctx.data
    if
        data.HumanPlayer == nil
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Player_Objects) ~= 'function'
        or type(game.ObjectSet_Values) ~= 'function'
    then
        return
    end
    local ok_set, set = pcall(game.Create_ObjectSet)
    if ok_set and set and pcall(game.Collect_Player_Objects, set, data.HumanPlayer) then
        for ref in game.ObjectSet_Values(set) do
            append_enemy_obj(ctx, ref, seen, out)
        end
    end
end

local function scan_spotted_map(ctx, map, seen, out)
    if type(map) ~= 'table' then
        return
    end
    for ref, spotted in pairs(map) do
        if spotted == true then
            append_enemy_obj(ctx, ref, seen, out)
        end
    end
end

---Collect fog-legal enemy works (StartsPreviouslyRevealed) and LOS-spotted units as plain tables.
---@param ctx table
---@return table[]
function M.collect_enemy_snapshot(ctx)
    local out, seen = {}, {}
    if type(ctx.game) ~= 'table' or type(ctx.data) ~= 'table' then
        return out
    end
    scan_human_player_objects(ctx, seen, out)
    scan_spotted_map(ctx, ctx.data.SpottedEnemyCompanies, seen, out)
    scan_spotted_map(ctx, ctx.data.SpottedEnemyEmplacements, seen, out)
    return out
end

---Clear stock passiveness flags on live GameplayData (non-Historical, non-Tutorial only).
---@param gd table?
---@param is_campaign boolean
---@return table
function M.sanitize_passive_flags(gd, is_campaign)
    local fixed = { ambush_zeroed = false, ceasefire_cleared = false }
    if type(gd) ~= 'table' or gd.IsNotHistorical == false or gd.TutorialActive == true then
        return fixed
    end
    if type(gd.DefenseAmbushDelay) == 'number' and gd.DefenseAmbushDelay > 0 then
        gd.DefenseAmbushDelay = 0
        fixed.ambush_zeroed = true
    end
    if not is_campaign and (gd.CeaseFire == true or gd.Surrender == true) then
        gd.CeaseFire = false
        gd.Surrender = false
        fixed.ceasefire_cleared = true
    end
    return fixed
end

---Detect current tactical era from live stock player tech states (never assumes Skirmish presets match).
---@param game table
---@param ai_player any
---@return 'early'|'mid'|'late'
function M.detect_era(game, ai_player)
    if type(game) ~= 'table' or ai_player == nil or type(game.Is_Object_In_State) ~= 'function' then
        return 'early'
    end
    if
        in_state(game, ai_player, 'TECH_MECH_OrdersSmokeRounds')
        or in_state(game, ai_player, 'TECH_INFCOM_FlameWarfare')
        or in_state(game, ai_player, 'TECH_AIRSUP_FlightTech_2')
    then
        return 'late'
    end
    if
        in_state(game, ai_player, 'TECH_MECH_GasShells')
        or in_state(game, ai_player, 'TECH_AIRSUP_FlightTech_1')
        or in_state(game, ai_player, 'TECH_MECH_OrdersRollingBarrage')
        or in_state(game, ai_player, 'TECH_MECH_AdvArtillery_1')
    then
        return 'mid'
    end
    return 'early'
end

---Dispatch directed recon along the planned attack axis (replaces stock blind ScoutCheck).
---@param ctx table
---@param target table
---@param asset string
---@param scout_company any?
---@return boolean
function M.execute_recon(ctx, target, asset, scout_company)
    if type(target) ~= 'table' or type(target.x) ~= 'number' or type(target.y) ~= 'number' then
        return false
    end
    if
        asset == 'recon_aircraft'
        and type(ctx.ability_mgr) == 'table'
        and type(ctx.ability_mgr.LaunchAirMission) == 'function'
    then
        local mission = ctx.recon_mission or 'COMPANY_AIRCRAFT_RECON'
        local ok, launched =
            pcall(ctx.ability_mgr.LaunchAirMission, ctx.ability_mgr, { x = target.x, y = target.y }, mission)
        if ok and launched == true then
            return true
        end
    end
    if
        scout_company ~= nil
        and type(ctx.server) == 'table'
        and type(ctx.server.Order_Company_With_Target_Position) == 'function'
    then
        local ok, ordered =
            pcall(ctx.server.Order_Company_With_Target_Position, scout_company, 'Attack', target.x, target.y)
        return ok and ordered ~= false
    end
    return false
end

local function list_has_near_friendly(game, data, list, tx, ty, defense)
    if type(list) ~= 'table' then
        return false
    end
    for _, ref in pairs(list) do
        if company_role(game, data, ref, defense) ~= 'support' then
            local fx, fy = obj_pos(game, ref, defense)
            if fx ~= nil and fy ~= nil then
                local dx, dy = fx - tx, fy - ty
                if dx * dx + dy * dy <= ARTY_FF_CLEARANCE_SQ then
                    return true
                end
            end
        end
    end
    return false
end

local function near_friendly_company(game, data, tx, ty, defense)
    if type(game) ~= 'table' or type(data) ~= 'table' or type(data.Assets) ~= 'table' then
        return false
    end
    return list_has_near_friendly(game, data, data.Assets.DefensiveCompanies, tx, ty, defense)
        or list_has_near_friendly(game, data, data.Assets.OffensiveCompanies, tx, ty, defense)
end

local function resolve_firing_battery(game, battery)
    if type(game) == 'table' and type(game.Get_Company_From_Object) == 'function' then
        local ok, company = pcall(game.Get_Company_From_Object, battery)
        if ok and company ~= nil and game.Is_Object_Valid(company) == true then
            return company
        end
    end
    return battery
end

local function dispatch_bomber_strike(ctx, support, target)
    if type(ctx.ability_mgr) ~= 'table' or type(ctx.ability_mgr.LaunchAirMission) ~= 'function' then
        return false
    end
    local ok, launched = pcall(
        ctx.ability_mgr.LaunchAirMission,
        ctx.ability_mgr,
        { x = target.x, y = target.y },
        support.ability
    )
    return ok and launched == true
end

local function dispatch_artillery_strike(ctx, battery, support, target)
    if
        battery == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Use_Ability_Item_With_Target_Position) ~= 'function'
    then
        return false
    end
    if
        support.role ~= 'smoke' and near_friendly_company(ctx.game, ctx.data, target.x, target.y, ctx.defense)
    then
        return false
    end
    local firing = resolve_firing_battery(ctx.game, battery)
    if type(ctx.server.Can_Ability_Target_Position) == 'function' then
        local ok_can, can =
            pcall(ctx.server.Can_Ability_Target_Position, firing, support.ability, target.x, target.y)
        if not ok_can or can ~= true then
            return false
        end
    end
    local ok, fired =
        pcall(ctx.server.Use_Ability_Item_With_Target_Position, firing, support.ability, target.x, target.y)
    return ok and fired == true
end

---Dispatch the selected fire-support spec (bomber via LaunchAirMission; artillery with FF clearance).
---@param ctx table
---@param battery any
---@param support V2FireSupportSpec
---@param target table
---@return boolean
function M.execute_fire_support(ctx, battery, support, target)
    if type(support) ~= 'table' or type(target) ~= 'table' then
        return false
    end
    if support.role == 'bomber' then
        return dispatch_bomber_strike(ctx, support, target)
    end
    return dispatch_artillery_strike(ctx, battery, support, target)
end

local function list_from_container(container, defense)
    if type(container) ~= 'table' then
        return {}
    end
    if type(defense) == 'table' and type(defense.extract_company_refs) == 'function' then
        local got = defense.extract_company_refs(container)
        if #got > 0 then
            return got
        end
    end
    local out = {}
    for _, ref in pairs(container) do
        if type(ref) ~= 'function' then
            out[#out + 1] = ref
        end
    end
    return out
end

local function is_stormtrooper_name(game, data, ref)
    local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(ref) or nil
    if type(name) ~= 'string' then
        return false
    end
    local tracked = type(data.ObjectsToTrack) == 'table' and data.ObjectsToTrack[name] or nil
    if tracked == 'INFANTRY_STORMTROOPER' then
        return true
    end
    local upper = string.upper(name)
    return string.find(upper, 'STORM', 1, true) ~= nil or string.find(upper, 'RAIDER', 1, true) ~= nil
end

local function is_owned_live_company(game, data, ref)
    if not ref or game.Is_Object_Valid(ref) ~= true or in_state(game, ref, 'Dead') then
        return false
    end
    if data.AIPlayer ~= nil and type(game.Get_Object_Owner_Player) == 'function' then
        return game.Get_Object_Owner_Player(ref) == data.AIPlayer
    end
    return true
end

local function append_attack_company(game, data, ref, seen, out, defense)
    if not is_owned_live_company(game, data, ref) then
        return
    end
    local id = type(game.Get_Object_ID) == 'function' and game.Get_Object_ID(ref) or ref
    if id == nil or seen[id] then
        return
    end
    local role = company_role(game, data, ref, defense)
    if role ~= 'infantry' and role ~= 'tank' then
        return
    end
    seen[id] = true
    local x, y = obj_pos(game, ref, defense)
    if x ~= nil and y ~= nil then
        out.sum_x, out.sum_y, out.pos_n = out.sum_x + x, out.sum_y + y, out.pos_n + 1
    end
    if role == 'tank' then
        out.tanks[#out.tanks + 1] = ref
    else
        out.infantry[#out.infantry + 1] = ref
        if is_stormtrooper_name(game, data, ref) then
            out.stormtroopers = out.stormtroopers + 1
        end
    end
end

---Collect ready offensive ground companies (excluding airborne/support) and wave/HQ positions.
---@param game table
---@param data table?
---@param defense table?
---@return table
function M.collect_attack_forces(game, data, defense)
    local out =
        { infantry = {}, tanks = {}, stormtroopers = 0, hq_x = 0, hq_y = 0, sum_x = 0, sum_y = 0, pos_n = 0 }
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return out
    end
    local hqx, hqy = obj_pos(game, data.MyHQTrench, defense)
    if hqx ~= nil and hqy ~= nil then
        out.hq_x, out.hq_y = hqx, hqy
    end
    local seen = {}
    local assets = type(data.Assets) == 'table' and data.Assets or nil
    local sources = {
        list_from_container(assets and assets.OffensiveCompanies, defense),
        list_from_container(data.OwnedForces, defense),
        list_from_container(assets and assets.DefensiveCompanies, defense),
    }
    for s = 1, #sources do
        local list = sources[s]
        for i = 1, #list do
            append_attack_company(game, data, list[i], seen, out, defense)
        end
    end
    if out.pos_n > 0 then
        out.wave_x, out.wave_y = out.sum_x / out.pos_n, out.sum_y / out.pos_n
    else
        out.wave_x, out.wave_y = out.hq_x, out.hq_y
    end
    return out
end

local function classify_battery(game, data, bat)
    local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(bat) or ''
    local kind = type(data.ObjectsToTrack) == 'table' and data.ObjectsToTrack[name] or nil
    local upper = type(name) == 'string' and string.upper(name) or ''
    if kind == 'ARTILLERY_SIEGE' or string.find(upper, 'SIEGE', 1, true) then
        return 'siege'
    end
    if
        kind == 'ARTILLERY_HEAVY'
        or kind == 'TRENCH_ARTILLERY_HEAVY'
        or string.find(upper, 'HOWITZER', 1, true)
        or string.find(upper, 'HEAVY', 1, true)
    then
        return 'heavy'
    end
    return 'light'
end

local function resolve_ready_battery(game, bat)
    local firing = resolve_firing_battery(game, bat)
    if not firing or game.Is_Object_Valid(firing) ~= true then
        return nil
    end
    local busy = in_state(game, firing, 'BarrageInProgress') or in_state(game, firing, 'CombatAbilityInUse')
    return busy and nil or firing
end

---Collect ready artillery asset flags and battery handles for Stage 2 fire-support selection.
---@param game table
---@param data table?
---@param wave_launched boolean
---@return table, table
function M.collect_attack_assets(game, data, wave_launched)
    local flags = {
        light_ready = false,
        heavy_ready = false,
        rolling_ready = false,
        smoke_ready = false,
        airburst_ready = false,
        gas_ready = false,
        siege_ready = false,
        recon_air_ready = false,
        balloon_ready = false,
        bomber_ready = false,
        wave_advancing = wave_launched == true,
    }
    local bats = {}
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return flags, bats
    end
    local list = type(data.AllMyArtillery) == 'table' and data.AllMyArtillery or {}
    for _, raw in pairs(list) do
        local firing = resolve_ready_battery(game, raw)
        if firing then
            local cls = classify_battery(game, data, firing)
            if cls == 'siege' then
                flags.siege_ready = true
                bats.siege = bats.siege or firing
            elseif cls == 'heavy' then
                flags.heavy_ready, flags.gas_ready, flags.airburst_ready = true, true, true
                bats.heavy = bats.heavy or firing
            else
                flags.light_ready, flags.rolling_ready, flags.smoke_ready = true, true, true
                bats.light = bats.light or firing
            end
        end
    end
    return flags, bats
end

---Pick the matching ready battery handle for a chosen Stage 2 fire-support option.
---@param bats table?
---@param support_id string?
---@return any
function M.select_battery_for_support(bats, support_id)
    if type(bats) ~= 'table' then
        return nil
    end
    if support_id == 'siege' then
        return bats.siege
    end
    if support_id == 'light_suppress' or support_id == 'rolling' or support_id == 'smoke' then
        return bats.light or bats.heavy
    end
    return bats.heavy or bats.light
end

---Launch a synchronized multi-company assault wave (refuses 1-by-1 trickles).
---@param ctx table
---@param companies table[]
---@param axis table
---@param min_wave integer
---@param max_wave integer
---@return integer
function M.execute_wave(ctx, companies, axis, min_wave, max_wave)
    if
        type(companies) ~= 'table'
        or #companies < min_wave
        or type(axis) ~= 'table'
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Order_Company_With_Target_Position) ~= 'function'
    then
        return 0
    end
    local sent = 0
    local cap = math.min(#companies, max_wave)
    for i = 1, cap do
        local ok = pcall(ctx.server.Order_Company_With_Target_Position, companies[i], 'Attack', axis.x, axis.y)
        if ok then
            sent = sent + 1
        end
    end
    return sent
end

return M
