-- Thin live Stage 2 Enemy Commander tactical attack & passiveness-fix adapter.
-- Zero forked stock files, Fog-of-War honest (StartsPreviouslyRevealed works readable in fog;
-- troops and Turret_* strictly gated on PGServer.Can_See_Position == true and IsInBrush ~= true).
-- Emits plain ID/coordinate/boolean snapshots only (zero engine userdata handles in V2/Core state).

local Defense = require('AI.V2_Strategies.V2_AI_Defense')

local M = {}

local ARTY_FF_CLEARANCE_SQ = 350 * 350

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
    local x, y = Defense.target_pos(game, ref)
    if x == nil or y == nil then
        return
    end
    local entry = build_enemy_entry(ctx, ref, id, x, y)
    if entry ~= nil then
        seen[id] = true
        out[#out + 1] = entry
    end
end

---Collect fog-legal enemy works (StartsPreviouslyRevealed) and LOS-spotted units as plain tables.
---@param ctx table
---@return table[]
function M.collect_enemy_snapshot(ctx)
    local out = {}
    local seen = {}
    local game = ctx.game
    local data = ctx.data
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return out
    end
    if
        data.HumanPlayer ~= nil
        and type(game.Create_ObjectSet) == 'function'
        and type(game.Collect_Player_Objects) == 'function'
        and type(game.ObjectSet_Values) == 'function'
    then
        local ok_set, set = pcall(game.Create_ObjectSet)
        if ok_set and set then
            local ok_col = pcall(game.Collect_Player_Objects, set, data.HumanPlayer)
            if ok_col then
                for ref in game.ObjectSet_Values(set) do
                    append_enemy_obj(ctx, ref, seen, out)
                end
            end
        end
    end
    if type(data.SpottedEnemyCompanies) == 'table' then
        for ref, spotted in pairs(data.SpottedEnemyCompanies) do
            if spotted == true then
                append_enemy_obj(ctx, ref, seen, out)
            end
        end
    end
    if type(data.SpottedEnemyEmplacements) == 'table' then
        for ref, spotted in pairs(data.SpottedEnemyEmplacements) do
            if spotted == true then
                append_enemy_obj(ctx, ref, seen, out)
            end
        end
    end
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

local function near_friendly_company(game, data, tx, ty)
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return false
    end
    local lists = {
        type(data.Assets) == 'table' and data.Assets.DefensiveCompanies or nil,
        type(data.Assets) == 'table' and data.Assets.OffensiveCompanies or nil,
    }
    for l = 1, #lists do
        local list = lists[l]
        if type(list) == 'table' then
            for _, ref in pairs(list) do
                local fx, fy = Defense.target_pos(game, ref)
                if fx ~= nil and fy ~= nil then
                    local dx, dy = fx - tx, fy - ty
                    if dx * dx + dy * dy <= ARTY_FF_CLEARANCE_SQ then
                        return true
                    end
                end
            end
        end
    end
    return false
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
    if
        battery == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Use_Ability_Item_With_Target_Position) ~= 'function'
    then
        return false
    end
    if support.role ~= 'smoke' and near_friendly_company(ctx.game, ctx.data, target.x, target.y) then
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
