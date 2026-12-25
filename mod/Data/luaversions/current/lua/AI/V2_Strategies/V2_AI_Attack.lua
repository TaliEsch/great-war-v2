-- Thin live Stage 2 Enemy Commander tactical attack & passiveness-fix adapter.
-- Zero forked stock files, Fog-of-War honest (StartsPreviouslyRevealed works readable in fog;
-- troops and Turret_* strictly gated on PGServer.Can_See_Position == true).

local M = {}

local function safe_pos(game, ref)
    if not ref or game.Is_Object_Valid(ref) ~= true then
        return nil, nil
    end
    local x = game.Get_Object_X(ref)
    local y = game.Get_Object_Y(ref)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return nil, nil
    end
    return x, y
end

local function can_see(server, ai_player, x, y)
    if type(server) ~= 'table' or type(server.Can_See_Position) ~= 'function' or ai_player == nil then
        return false
    end
    local ok, vis = pcall(server.Can_See_Position, ai_player, x, y)
    return ok and vis == true
end

local function flag_set(tbl, id)
    return type(tbl) == 'table' and tbl[id] == true
end

local function build_enemy_entry(ctx, ref, id, x, y)
    local rule = ctx.attack_rule
    if type(rule) ~= 'table' or type(rule.classify_object) ~= 'function' then
        return nil
    end
    local type_name = ctx.game.Get_Object_Type_Name(ref)
    local kind, revealed = rule.classify_object(type_name)
    if kind == nil then
        return nil
    end
    local ai_player = type(ctx.data) == 'table' and ctx.data.AIPlayer or nil
    local visible = can_see(ctx.server, ai_player, x, y)
    if not revealed and not visible then
        return nil
    end
    return {
        id = id,
        ref = ref,
        type_name = type_name,
        x = x,
        y = y,
        visible = visible,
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
    local x, y = safe_pos(game, ref)
    if x == nil or y == nil then
        return
    end
    local entry = build_enemy_entry(ctx, ref, id, x, y)
    if entry ~= nil then
        seen[id] = true
        out[#out + 1] = entry
    end
end

---Collect fog-legal enemy works (StartsPreviouslyRevealed) and LOS-spotted units only.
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
    then
        local set = game.Create_ObjectSet()
        pcall(game.Collect_Player_Objects, data.HumanPlayer, set)
        for ref in game.ObjectSet_Values(set) do
            append_enemy_obj(ctx, ref, seen, out)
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

---Detect current tactical era from live stock player tech states (never assumes Skirmish presets match).
---@param game table
---@param ai_player any
---@return 'early'|'mid'|'late'
function M.detect_era(game, ai_player)
    if type(game) ~= 'table' or ai_player == nil or type(game.Is_Object_In_State) ~= 'function' then
        return 'early'
    end
    local function has(st)
        local ok, res = pcall(game.Is_Object_In_State, ai_player, st)
        return ok and res == true
    end
    if
        has('TECH_MECH_OrdersSmokeRounds')
        or has('TECH_INFCOM_FlameWarfare')
        or has('TECH_AIRSUP_FlightTech_2')
    then
        return 'late'
    end
    if
        has('TECH_MECH_GasShells')
        or has('TECH_AIRSUP_FlightTech_1')
        or has('TECH_MECH_OrdersRollingBarrage')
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
        local ok =
            pcall(ctx.ability_mgr.LaunchAirMission, ctx.ability_mgr, { x = target.x, y = target.y }, mission)
        if ok then
            return true
        end
    end
    if
        scout_company ~= nil
        and type(ctx.server) == 'table'
        and type(ctx.server.Order_Company_With_Target_Position) == 'function'
    then
        local ok =
            pcall(ctx.server.Order_Company_With_Target_Position, scout_company, 'Attack', target.x, target.y)
        return ok
    end
    return false
end

---Fire the selected artillery ability onto `(target.x, target.y)` if the battery can legally target it.
---@param ctx table
---@param battery any
---@param support V2FireSupportSpec
---@param target table
---@return boolean
function M.execute_fire_support(ctx, battery, support, target)
    if
        battery == nil
        or type(support) ~= 'table'
        or type(target) ~= 'table'
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Use_Ability_Item_With_Target_Position) ~= 'function'
    then
        return false
    end
    if type(ctx.server.Can_Ability_Target_Position) == 'function' then
        local ok_can, can =
            pcall(ctx.server.Can_Ability_Target_Position, battery, support.ability, target.x, target.y)
        if not ok_can or can ~= true then
            return false
        end
    end
    local ok, fired =
        pcall(ctx.server.Use_Ability_Item_With_Target_Position, battery, support.ability, target.x, target.y)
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
