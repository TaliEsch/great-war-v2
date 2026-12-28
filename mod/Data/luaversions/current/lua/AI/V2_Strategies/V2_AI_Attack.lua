-- Thin live Stage 2 Enemy Commander tactical attack & passiveness-fix adapter.
-- Zero forked stock files, pure policy (no host globals or top-level require; receives
-- `Defense` helper table via `ctx.defense` or parameter), Fog-of-War honest
-- (`StartsPreviouslyRevealed` works readable in fog; troops and `Turret_*` strictly gated
-- on `PGServer.Can_See_Position == true` and `IsInBrush ~= true`).
-- Emits plain ID/coordinate/boolean snapshots only (zero engine userdata handles in V2/Core state).

local M = {}

local unit_traits = nil

---Attach the shared `V2_AI_UnitTraits` module (optional; keeps standalone tests working if nil).
---@param traits table?
function M.set_unit_traits(traits)
    unit_traits = type(traits) == 'table' and traits or nil
end

local function traits_mod(ctx)
    if type(ctx) == 'table' and type(ctx.traits) == 'table' then
        return ctx.traits
    end
    return unit_traits
end

local function trait_feature(ctx, name)
    local tm = traits_mod(ctx)
    if tm == nil or type(tm.feature_enabled) ~= 'function' then
        return false
    end
    local ov = type(ctx) == 'table' and ctx.trait_overrides or nil
    return tm.feature_enabled(name, ov)
end

local function company_profile(ctx, ref)
    local tm = traits_mod(ctx)
    if tm ~= nil and type(tm.get_profile) == 'function' then
        return tm.get_profile(ctx.game, ctx.data, ref, ctx.trait_cache)
    end
    return nil
end

local function record_trait_stat(ctx, feat, field)
    local st = type(ctx) == 'table' and ctx.trait_stats or nil
    if type(st) ~= 'table' then
        return
    end
    local row = st[feat]
    if type(row) ~= 'table' then
        row = { eligible = 0, fired = 0 }
        st[feat] = row
    end
    row[field] = (row[field] or 0) + 1
end

local ARTY_FF_CLEARANCE_SQ = 350 * 350
local HQ_THREAT_RADIUS_SQ = 3600 * 3600
-- Exact stock ObjectStates.xml weather lockout states (Heavy Fog also blocks Observation Balloons).
local AIR_LOCKOUT_STATES = { 'TacticalRainAircraftLockout', 'TacticalHeavyFogLockout' }
local RAIN_SLOW_STATES =
    { 'TacticalMovementSpeedDecrease', 'RegionEventRainySeason', 'TacticalRainAircraftLockout' }
local BALLOON_LOCKOUT_STATE = 'TacticalHeavyFogLockout'

local function obj_pos(game, ref, defense)
    if type(defense) == 'table' and type(defense.target_pos) == 'function' then
        return defense.target_pos(game, ref)
    end
    return nil, nil
end

local function company_role(game, data, ref, defense)
    if type(defense) == 'table' and type(defense.classify_company_role) == 'function' then
        return defense.classify_company_role(game, data, ref)
    end
    return 'infantry', true
end

local function resolve_firing_battery(game, battery, defense)
    if type(defense) == 'table' and type(defense.resolve_artillery_company) == 'function' then
        return defense.resolve_artillery_company(game, battery)
    end
    return battery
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

local function read_attr(game, player, attr)
    if type(game) ~= 'table' or player == nil or type(game.Get_Object_Attribute_Value) ~= 'function' then
        return 0
    end
    local ok, val = pcall(game.Get_Object_Attribute_Value, player, attr)
    return (ok and type(val) == 'number') and val or 0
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

local function is_suppressed_now(map, id, cur_tick)
    if type(map) ~= 'table' or id == nil then
        return false
    end
    local val = map[id]
    if val == true then
        return true
    end
    return type(val) == 'number' and val > (cur_tick or 0)
end

local function is_blocked_by_fog_or_origin(game, ref, x, y, revealed, visible, explicit_objective, free_vision)
    if x == 0 and y == 0 and not explicit_objective and not visible then
        return true
    end
    if free_vision == true then
        return false
    end
    return not revealed and (not visible or in_state(game, ref, 'IsInBrush'))
end

-- Keep enemy snapshot bounded for V2/Util.lua's 2048-node util.copy cap (even with painted-ground
-- annotations): skip unused work classes, omit falsy flags, and prioritize objectives/units ahead of wire.
local MAX_ENEMY_SNAPSHOT = 88
local MAX_ANNOTATED_ANCHORS = 36
local SKIP_SNAPSHOT_KINDS = {
    CONNECTOR = true,
    SPUR_SUPPORT = true,
    BUNKER = true,
}

local function snapshot_priority(rule, entry)
    if type(rule) ~= 'table' or type(rule.classify_object) ~= 'function' then
        return 2
    end
    local kind = rule.classify_object(entry.type_name)
    if kind == 'CONTROL_POINT' or kind == 'HQ' or kind == 'COMPANY' or kind == 'TURRET_GUN' then
        return 1
    end
    if kind == 'FIRING_TRENCH' or kind == 'FORT_TURRET' or kind == 'SPUR_MG' or kind == 'SPUR_MG_CONCRETE' then
        return 2
    end
    if kind == 'SPUR_MORTAR' or kind == 'SPUR_MORTAR_CONCRETE' then
        return 2
    end
    return 3
end

local function cap_enemy_snapshot(out, rule)
    if #out <= MAX_ENEMY_SNAPSHOT then
        return out
    end
    local buckets = { {}, {}, {} }
    for i = 1, #out do
        local p = snapshot_priority(rule, out[i])
        local b = buckets[p]
        b[#b + 1] = out[i]
    end
    local capped = {}
    for p = 1, 3 do
        local b = buckets[p]
        for i = 1, #b do
            if #capped >= MAX_ENEMY_SNAPSHOT then
                return capped
            end
            capped[#capped + 1] = b[i]
        end
    end
    return capped
end

local function true_or_nil(flag)
    if flag then
        return true
    end
    return nil
end

local function is_target_suppressed(ctx, id)
    return is_suppressed_now(ctx.suppressed_ids, id, ctx.attack_ticks)
        or is_suppressed_now(ctx.failed_fire_ids, id, ctx.attack_ticks)
end

local function company_in_cover(ctx, ref, visible, kind)
    if not visible or kind ~= 'COMPANY' then
        return false
    end
    if company_role(ctx.game, ctx.data, ref, ctx.defense) == 'tank' then
        return false
    end
    return in_state(ctx.game, ref, 'CoverRegionDamageReduction') or in_state(ctx.game, ref, 'InCoverRegion')
end

local function build_enemy_entry(ctx, ref, id, x, y, explicit_objective)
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
    if kind == nil or SKIP_SNAPSHOT_KINDS[kind] then
        return nil
    end
    local dead = in_state(game, ref, 'Dead')
    if dead and not revealed then
        return nil
    end
    local ai_player = type(ctx.data) == 'table' and ctx.data.AIPlayer or nil
    local free_vision = ctx.free_vision == true
    local visible = (not dead) and (free_vision or can_see(ctx.server, ai_player, x, y))
    if is_blocked_by_fog_or_origin(game, ref, x, y, revealed, visible, explicit_objective, free_vision) then
        return nil
    end
    return {
        id = id,
        type_name = type_name,
        x = x,
        y = y,
        visible = true_or_nil(visible),
        destroyed = true_or_nil(dead),
        scouted = true_or_nil(flag_set(ctx.scouted_ids, id)),
        suppressed = true_or_nil(is_target_suppressed(ctx, id)),
        in_cover = true_or_nil(company_in_cover(ctx, ref, visible, kind)),
    }
end

local function append_enemy_obj(ctx, ref, seen, out, explicit_objective)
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
    local entry = build_enemy_entry(ctx, ref, id, x, y, explicit_objective)
    if entry ~= nil then
        seen[id] = true
        out[#out + 1] = entry
    end
end

local function scan_attack_targets(ctx, seen, out)
    local targets = type(ctx.data) == 'table'
            and type(ctx.data.AttackTargets) == 'table'
            and ctx.data.AttackTargets
        or nil
    if not targets then
        return
    end
    if type(targets.Targets) == 'table' then
        for _, ref in pairs(targets.Targets) do
            append_enemy_obj(ctx, ref, seen, out, true)
        end
    end
    if targets.HQTrench ~= nil then
        append_enemy_obj(ctx, targets.HQTrench, seen, out, true)
    end
end

local function scan_human_player_objects(ctx, seen, out, visitor)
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
            visitor(ctx, ref, seen, out)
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
    scan_attack_targets(ctx, seen, out)
    scan_human_player_objects(ctx, seen, out, append_enemy_obj)
    scan_spotted_map(ctx, ctx.data.SpottedEnemyCompanies, seen, out)
    scan_spotted_map(ctx, ctx.data.SpottedEnemyEmplacements, seen, out)
    return cap_enemy_snapshot(out, ctx.attack_rule)
end

local NON_COMBAT_VISIBLE = {
    'AIR',
    'ARTY',
    'ARTILLERY',
    'BALLOON',
    'DESTROYABLE',
    'SPAWNER',
    'INVENTORY',
    'ABILITY',
    'SPELL',
    'EFFECT',
    'INVISIBLE',
    'HARDPOINT',
    'DECAL',
    'VOTER',
    'DUMMY',
    'PROJECTILE',
    'UNIT_INF',
}

local function is_combat_visible_target(upper)
    if upper == '' then
        return false
    end
    for i = 1, #NON_COMBAT_VISIBLE do
        if string.find(upper, NON_COMBAT_VISIBLE[i], 1, true) ~= nil then
            return false
        end
    end
    return string.find(upper, 'COMPANY', 1, true) ~= nil
        or string.find(upper, 'TANK', 1, true) ~= nil
        or string.find(upper, 'TURRET', 1, true) ~= nil
        or string.find(upper, 'SPUR_MG', 1, true) ~= nil
        or string.find(upper, 'SPUR_MORTAR', 1, true) ~= nil
end

local function build_visible_enemy_entry(ctx, ref, x, y, upper)
    return {
        ref = ref,
        x = x,
        y = y,
        is_tank = company_role(ctx.game, ctx.data, ref, ctx.defense) == 'tank',
        is_turret = string.find(upper, 'TURRET', 1, true) ~= nil or string.find(upper, 'SPUR_', 1, true) ~= nil,
    }
end

local function visible_enemy_id(game, data, ref, seen, free_vision)
    if not ref or game.Is_Object_Valid(ref) ~= true or is_own_object(game, data, ref) then
        return nil
    end
    local id = type(game.Get_Object_ID) == 'function' and game.Get_Object_ID(ref) or ref
    if id == nil or seen[id] or in_state(game, ref, 'Dead') then
        return nil
    end
    if free_vision ~= true and in_state(game, ref, 'IsInBrush') then
        return nil
    end
    return id
end

local function append_visible_enemy_ref(ctx, ref, seen, out)
    local game, data = ctx.game, ctx.data
    local free_vision = ctx.free_vision == true
    local id = visible_enemy_id(game, data, ref, seen, free_vision)
    if id == nil then
        return
    end
    local tname = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(ref) or ''
    local upper = type(tname) == 'string' and string.upper(tname) or ''
    if not is_combat_visible_target(upper) then
        return
    end
    local x, y = obj_pos(game, ref, ctx.defense)
    if x ~= nil and y ~= nil and (free_vision or can_see(ctx.server, data.AIPlayer, x, y)) then
        seen[id] = true
        out[#out + 1] = build_visible_enemy_entry(ctx, ref, x, y, upper)
    end
end

local function scan_visible_human_objects(ctx, seen, out)
    scan_human_player_objects(ctx, seen, out, append_visible_enemy_ref)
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
    if type(container.GetObjects) == 'function' or type(container.GetList) == 'function' then
        return {}
    end
    local out = {}
    for _, ref in pairs(container) do
        if type(ref) ~= 'function' then
            out[#out + 1] = ref
        end
    end
    return out
end

---Collect fog-legal LOS-visible enemy combat references for assault engagement (never relies solely on
---stock `SpottedEnemyCompanies`, which is empty when V2 replaces `OffenseManager:Director`).
---@param ctx table
---@return table[]
function M.collect_visible_enemy_refs(ctx)
    local out, seen = {}, {}
    if type(ctx) ~= 'table' or type(ctx.game) ~= 'table' or type(ctx.data) ~= 'table' then
        return out
    end
    local spotted = type(ctx.data.SpottedEnemyCompanies) == 'table' and ctx.data.SpottedEnemyCompanies or nil
    if spotted then
        for ref, flag in pairs(spotted) do
            if flag == true then
                append_visible_enemy_ref(ctx, ref, seen, out)
            end
        end
    end
    local enemy_forces = list_from_container(ctx.data.EnemyForces, ctx.defense)
    for i = 1, #enemy_forces do
        append_visible_enemy_ref(ctx, enemy_forces[i], seen, out)
    end
    scan_visible_human_objects(ctx, seen, out)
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

local function detect_air_nation(game, data)
    local ai_player = type(data) == 'table' and data.AIPlayer or nil
    if read_attr(game, ai_player, 'AircraftWingGermanCount') > 0 then
        return 'GERMAN'
    end
    if read_attr(game, ai_player, 'AircraftWingBritishCount') > 0 then
        return 'BRITISH'
    end
    if read_attr(game, ai_player, 'AircraftWingFrenchCount') > 0 then
        return 'FRENCH'
    end
    local faction = type(data) == 'table' and data.PlayerFaction or nil
    if faction == nil and ai_player ~= nil and type(game.Get_Player_Faction) == 'function' then
        local ok_f, fac = pcall(game.Get_Player_Faction, ai_player)
        if ok_f and type(fac) == 'string' then
            faction = fac
        end
    end
    return faction == 'Faction1' and 'BRITISH' or 'GERMAN'
end

---Resolve the exact stock faction-specific reinforcement object name for an air mission role.
---@param game table
---@param data table?
---@param role 'RECON'|'BOMBING_RUN'
---@return string
function M.resolve_air_mission(game, data, role)
    return 'COMPANY_AIRCRAFT_' .. detect_air_nation(game, data) .. '_' .. role
end

local function launch_air_mission(ctx, target, mission)
    if type(ctx.ability_mgr) ~= 'table' or type(ctx.ability_mgr.LaunchAirMission) ~= 'function' then
        return false
    end
    -- Stock AbilityManager:LaunchAirMission returns (objOrNil, fail_reason), never boolean true.
    local ok, launched =
        pcall(ctx.ability_mgr.LaunchAirMission, ctx.ability_mgr, { x = target.x, y = target.y }, mission)
    return ok and launched ~= nil and launched ~= false
end

local function list_has_valid_balloon(game, list)
    if type(list) ~= 'table' then
        return false
    end
    for _, b in pairs(list) do
        if b and game.Is_Object_Valid(b) == true and not in_state(game, b, 'Dead') then
            return true
        end
    end
    return false
end

local function has_live_balloon(game, data, ability_mgr)
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return false
    end
    if data.AIPlayer ~= nil and in_state(game, data.AIPlayer, BALLOON_LOCKOUT_STATE) then
        return false
    end
    local am_gd = type(data.AirMissions) == 'table' and data.AirMissions.MyBalloonObjects or nil
    local am_mgr = type(ability_mgr) == 'table' and ability_mgr.MyBalloonObjects or nil
    return list_has_valid_balloon(game, am_mgr)
        or list_has_valid_balloon(game, data.MyBalloonObjects)
        or list_has_valid_balloon(game, am_gd)
end

local function execute_balloon_recon(ctx)
    if not has_live_balloon(ctx.game, ctx.data, ctx.ability_mgr) then
        return false
    end
    if type(ctx.ability_mgr) == 'table' and type(ctx.ability_mgr.AdjustBalloons) == 'function' then
        pcall(ctx.ability_mgr.AdjustBalloons, ctx.ability_mgr)
    end
    return true
end

local BEHAVIOR_CONTAINER_KEYS = { 'DefensiveCompanies', 'OffensiveCompanies', 'AttackForce', 'RallyForce' }

local function clear_company_behaviors(data, ref)
    if type(data) ~= 'table' or type(data.Assets) ~= 'table' then
        return
    end
    for i = 1, #BEHAVIOR_CONTAINER_KEYS do
        local c = data.Assets[BEHAVIOR_CONTAINER_KEYS[i]]
        if type(c) == 'table' and type(c.FindObject) == 'function' and type(c.ClearBehaviors) == 'function' then
            local ok_f, entry = pcall(c.FindObject, c, ref)
            if ok_f and type(entry) == 'table' and type(entry.behaviors) == 'table' then
                pcall(c.ClearBehaviors, entry)
            end
        end
    end
end

local function issue_ground_move(ctx, company, x, y)
    if type(ctx.defense) == 'table' and type(ctx.defense.issue_ground_move) == 'function' then
        return ctx.defense.issue_ground_move(ctx, company, x, y)
    end
    if
        company == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Order_Company_With_Target_Position) ~= 'function'
    then
        return false
    end
    local ok, ordered = pcall(ctx.server.Order_Company_With_Target_Position, company, 'MoveToLocation', x, y)
    return ok and ordered ~= false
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
    if asset == 'balloon' then
        return execute_balloon_recon(ctx)
    end
    if asset == 'recon_aircraft' then
        local mission = ctx.recon_mission or M.resolve_air_mission(ctx.game, ctx.data, 'RECON')
        if launch_air_mission(ctx, target, mission) then
            return true
        end
    end
    if scout_company ~= nil then
        clear_company_behaviors(ctx.data, scout_company)
        return issue_ground_move(ctx, scout_company, target.x, target.y)
    end
    return false
end

local function list_has_near_friendly(game, data, container, tx, ty, defense)
    local refs = list_from_container(container, defense)
    for i = 1, #refs do
        local ref = refs[i]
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
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return false
    end
    local assets = type(data.Assets) == 'table' and data.Assets or nil
    return list_has_near_friendly(game, data, assets and assets.DefensiveCompanies, tx, ty, defense)
        or list_has_near_friendly(game, data, assets and assets.OffensiveCompanies, tx, ty, defense)
        or list_has_near_friendly(game, data, data.OwnedForces, tx, ty, defense)
end

local function dispatch_bomber_strike(ctx, support, target)
    local mission = (
        type(support.ability) == 'string' and string.find(support.ability, 'COMPANY_AIRCRAFT_', 1, true)
    )
            and support.ability
        or M.resolve_air_mission(ctx.game, ctx.data, 'BOMBING_RUN')
    return launch_air_mission(ctx, target, mission)
end

local function smoke_aim_point(ctx, target)
    local tx, ty = target.x, target.y
    if type(ctx.wave_x) ~= 'number' or type(ctx.wave_y) ~= 'number' then
        return tx, ty
    end
    local dx, dy = ctx.wave_x - tx, ctx.wave_y - ty
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 300.0 then
        return tx, ty
    end
    -- Place smoke cloud strictly on the segment between target and advancing wave (500..1100u ahead of enemy line).
    local offset = d <= 500.0 and (d * 0.5) or math.min(d, math.min(1100.0, math.max(500.0, d * 0.45)))
    return tx + (dx / d) * offset, ty + (dy / d) * offset
end

local function dispatch_artillery_strike(ctx, battery, support, target)
    if
        battery == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Use_Ability_Item_With_Target_Position) ~= 'function'
    then
        return false
    end
    local aim_x, aim_y = target.x, target.y
    if support.role == 'smoke' then
        aim_x, aim_y = smoke_aim_point(ctx, target)
    elseif near_friendly_company(ctx.game, ctx.data, aim_x, aim_y, ctx.defense) then
        return false
    end
    local firing = resolve_firing_battery(ctx.game, battery, ctx.defense)
    if type(ctx.server.Can_Ability_Target_Position) == 'function' then
        local ok_can, can = pcall(ctx.server.Can_Ability_Target_Position, firing, support.ability, aim_x, aim_y)
        if not ok_can or can ~= true then
            return false
        end
    end
    local ok, fired
    if support.role == 'rolling' then
        -- Exact stock rolling-barrage facing convention (AbilityManager.lua:615-619, build 17044257):
        -- 0 creeps northbound (+Y, spotter/HQ south of target) and 180 creeps southbound (-Y).
        local hqy = type(ctx.hq_y) == 'number' and ctx.hq_y or 0
        local facing = (hqy < aim_y) and 0 or 180
        ok, fired = pcall(
            ctx.server.Use_Ability_Item_With_Target_Position,
            firing,
            support.ability,
            aim_x,
            aim_y,
            facing
        )
    else
        ok, fired =
            pcall(ctx.server.Use_Ability_Item_With_Target_Position, firing, support.ability, aim_x, aim_y)
    end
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

local function is_stormtrooper_name(game, data, ref)
    if unit_traits ~= nil and type(unit_traits.get_profile) == 'function' then
        local p = unit_traits.get_profile(game, data, ref)
        return p.role == 'infantry' and p.wave_slot == 'lead_assault'
    end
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

local function scan_player_company_fallback(game, data, seen, out, defense)
    if type(defense) ~= 'table' or type(defense.for_each_player_object) ~= 'function' then
        return
    end
    defense.for_each_player_object(game, data.AIPlayer, function(ref)
        local ok_cls, cls = pcall(game.Get_Object_Classification, ref)
        if ok_cls and cls == 'Company' then
            append_attack_company(game, data, ref, seen, out, defense)
        end
    end)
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
    scan_player_company_fallback(game, data, seen, out, defense)
    if out.pos_n > 0 then
        out.wave_x, out.wave_y = out.sum_x / out.pos_n, out.sum_y / out.pos_n
    else
        out.wave_x, out.wave_y = out.hq_x, out.hq_y
    end
    return out
end

local function is_siege_battery(game, data, firing, raw)
    for _, obj in ipairs({ firing, raw }) do
        local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(obj) or ''
        local kind = type(data.ObjectsToTrack) == 'table' and data.ObjectsToTrack[name] or nil
        local upper = type(name) == 'string' and string.upper(name) or ''
        if kind == 'ARTILLERY_SIEGE' or string.find(upper, 'SIEGE', 1, true) then
            return true
        end
    end
    return false
end

local function classify_battery(game, data, firing, raw, defense)
    if is_siege_battery(game, data, firing, raw) then
        return 'siege'
    end
    if type(defense) == 'table' and type(defense.is_heavy_battery) == 'function' then
        if defense.is_heavy_battery(game, data, firing, raw) then
            return 'heavy'
        end
    end
    local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(firing) or ''
    local upper = type(name) == 'string' and string.upper(name) or ''
    if string.find(upper, 'HOWITZER', 1, true) or string.find(upper, 'HEAVY', 1, true) then
        return 'heavy'
    end
    return 'light'
end

local function resolve_ready_battery(game, bat, defense)
    local firing = resolve_firing_battery(game, bat, defense)
    if not firing then
        return nil
    end
    local ok_v, valid = pcall(game.Is_Object_Valid, firing)
    if not ok_v or valid ~= true then
        return nil
    end
    local busy = in_state(game, firing, 'BarrageInProgress') or in_state(game, firing, 'CombatAbilityInUse')
    return busy and nil or firing
end

local function is_bad_air_weather(game, ai_player)
    for i = 1, #AIR_LOCKOUT_STATES do
        if in_state(game, ai_player, AIR_LOCKOUT_STATES[i]) then
            return true
        end
    end
    return false
end

local function has_ready_air_wing(game, data, defense)
    local ai_player = data.AIPlayer
    if ai_player == nil or is_bad_air_weather(game, ai_player) then
        return false
    end
    local wings = read_attr(game, ai_player, 'AircraftWingGermanCount')
        + read_attr(game, ai_player, 'AircraftWingBritishCount')
        + read_attr(game, ai_player, 'AircraftWingFrenchCount')
    if wings <= 0 then
        return false
    end
    local min_sup = type(data.Currency_AirSupportMinimum) == 'number' and data.Currency_AirSupportMinimum or 300
    local supply = (type(defense) == 'table' and type(defense.read_supply) == 'function')
            and defense.read_supply(game, data)
        or (type(game.Get_Player_Currency) == 'function' and game.Get_Player_Currency(ai_player) or 0)
    return supply >= min_sup
end

local function resolve_siege_caster(game, data)
    local spawner = data.SpawnObject
    if not spawner or game.Is_Object_Valid(spawner) ~= true or (data.SiegeArtilleryDelay or 0) >= 1 then
        return nil
    end
    if not in_state(game, data.AIPlayer, 'TECH_MECH_AdvArtillery_1') then
        return nil
    end
    return spawner
end

local function sort_companies_by_axis(game, companies, axis, defense)
    local scored = {}
    local ax, ay = axis.x, axis.y
    for i = 1, #companies do
        local ref = companies[i]
        local cx, cy = obj_pos(game, ref, defense)
        local d2 = math.huge
        if cx ~= nil and cy ~= nil then
            local dx, dy = cx - ax, cy - ay
            d2 = dx * dx + dy * dy
        end
        scored[#scored + 1] = { ref = ref, x = cx, y = cy, d2 = d2, idx = i }
    end
    table.sort(scored, function(a, b)
        if a.d2 == b.d2 then
            return a.idx < b.idx
        end
        return a.d2 < b.d2
    end)
    return scored
end

local function collect_ground_refs(forces)
    local all = {}
    local tanks = forces.tanks or {}
    local inf = forces.infantry or {}
    for i = 1, #tanks do
        all[#all + 1] = tanks[i]
    end
    for i = 1, #inf do
        all[#all + 1] = inf[i]
    end
    return all
end

local function mean_scored_pos(scored, count)
    local k = math.min(math.max(1, count or 3), #scored)
    local sx, sy, n = 0, 0, 0
    for i = 1, k do
        if scored[i].x ~= nil and scored[i].y ~= nil then
            sx, sy, n = sx + scored[i].x, sy + scored[i].y, n + 1
        end
    end
    if n > 0 then
        return sx / n, sy / n
    end
    return nil, nil
end

---Compute the leading vanguard position (closest `count` ground companies to `axis`) so rear trench
---garrisons never anchor `(wave_x, wave_y)` far behind the advancing assault spearhead.
---@param game table
---@param forces table
---@param axis table?
---@param count integer
---@param defense table?
---@return number, number
function M.compute_vanguard_pos(game, forces, axis, count, defense)
    local fallback_x = forces.wave_x or forces.hq_x or 0
    local fallback_y = forces.wave_y or forces.hq_y or 0
    if type(axis) ~= 'table' or type(axis.x) ~= 'number' or type(axis.y) ~= 'number' then
        return fallback_x, fallback_y
    end
    local all = collect_ground_refs(forces)
    if #all == 0 then
        return forces.hq_x or 0, forces.hq_y or 0
    end
    local mx, my = mean_scored_pos(sort_companies_by_axis(game, all, axis, defense), count)
    if mx ~= nil and my ~= nil then
        return mx, my
    end
    return fallback_x, fallback_y
end

local function scan_battery_source(game, data, source, defense, flags, bats, seen)
    local refs = list_from_container(source, defense)
    for i = 1, #refs do
        local raw = refs[i]
        local firing = resolve_ready_battery(game, raw, defense)
        if firing and not seen[firing] then
            seen[firing] = true
            local cls = classify_battery(game, data, firing, raw, defense)
            if cls == 'siege' then
                flags.siege_ready = true
                bats.siege = bats.siege or firing
            elseif cls == 'heavy' then
                flags.heavy_ready = true
                bats.heavy = bats.heavy or firing
            else
                flags.light_ready = true
                bats.light = bats.light or firing
            end
        end
    end
end

local function scan_artillery_assets(game, data, defense, flags, bats)
    local ai_player = data.AIPlayer
    local seen = {}
    local assets = type(data.Assets) == 'table' and data.Assets or nil
    scan_battery_source(game, data, data.AllMyArtillery, defense, flags, bats, seen)
    scan_battery_source(game, data, assets and assets.ARTILLERY_LIGHT, defense, flags, bats, seen)
    scan_battery_source(game, data, assets and assets.ARTILLERY_HEAVY, defense, flags, bats, seen)
    flags.gas_ready = flags.heavy_ready and in_state(game, ai_player, 'TECH_MECH_GasShells')
    flags.airburst_ready = flags.heavy_ready and in_state(game, ai_player, 'TECH_MECH_TimedExplShells')
    flags.rolling_ready = flags.light_ready and in_state(game, ai_player, 'TECH_MECH_OrdersRollingBarrage')
    flags.smoke_ready = flags.light_ready and in_state(game, ai_player, 'TECH_MECH_OrdersSmokeRounds')
end

---Collect ready artillery, stock SpawnObject siege, air wing, and balloon readiness flags.
---@param game table
---@param data table?
---@param wave_launched boolean
---@param defense table?
---@param ability_mgr table?
---@return table, table
function M.collect_attack_assets(game, data, wave_launched, defense, ability_mgr)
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
    scan_artillery_assets(game, data, defense, flags, bats)
    if not flags.siege_ready then
        local spawner = resolve_siege_caster(game, data)
        if spawner ~= nil then
            flags.siege_ready = true
            bats.siege = spawner
        end
    end
    if has_ready_air_wing(game, data, defense) then
        flags.recon_air_ready = true
        flags.bomber_ready = in_state(game, data.AIPlayer, 'TECH_AIRSUP_FlightTech_2')
    end
    flags.balloon_ready = has_live_balloon(game, data, ability_mgr)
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

local function count_hq_garrison(game, data)
    if
        type(data) ~= 'table'
        or data.MyHQTrench == nil
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Get_Companies_Occupying_Trench) ~= 'function'
        or type(game.ObjectSet_Values) ~= 'function'
    then
        return 0
    end
    local ok_s, set = pcall(game.Create_ObjectSet)
    if not ok_s or not set or not pcall(game.Get_Companies_Occupying_Trench, data.MyHQTrench, set) then
        return 0
    end
    local count = 0
    for _ in game.ObjectSet_Values(set) do
        count = count + 1
    end
    return count
end

local function is_hq_threatened(enemies, forces)
    for i = 1, #enemies do
        local e = enemies[i]
        if e.visible == true and e.destroyed ~= true then
            local dx, dy = (e.x or 0) - forces.hq_x, (e.y or 0) - forces.hq_y
            if dx * dx + dy * dy <= HQ_THREAT_RADIUS_SQ then
                return true
            end
        end
    end
    return false
end

---Return true when `companies` is the live `DefensiveCompanies:GetList()` reference.
---@param data table?
---@param companies table?
---@return boolean
function M.is_defensive_companies_list(data, companies)
    local dc = type(data) == 'table' and type(data.Assets) == 'table' and data.Assets.DefensiveCompanies
    if type(dc) == 'table' and type(dc.GetList) == 'function' then
        local ok, list = pcall(dc.GetList, dc)
        return ok and list == companies
    end
    return false
end

---Collect plain Threat-Based HQ Defence status for reactive rebalance evaluation.
---@param game table
---@param data table?
---@param enemies table[]
---@param forces table
---@return table
function M.collect_hq_status(game, data, enemies, forces)
    local hq_threatened = is_hq_threatened(enemies, forces)
    return {
        hq_garrison = count_hq_garrison(game, data),
        hq_threatened = hq_threatened,
        front_screens_approaches = not hq_threatened,
        available_reserves = #forces.infantry,
    }
end

---Execute a reactive HQ scramble when Threat-Based HQ Defence requests garrisoning.
---Removes the scrambled company from `forces.infantry` so same-tick waves never overwrite its order.
---@param ctx table
---@param action string?
---@param forces table
---@return boolean
function M.execute_rebalance(ctx, action, forces)
    if
        action ~= 'SCRAMBLE_HQ'
        or type(ctx.data) ~= 'table'
        or ctx.data.MyHQTrench == nil
        or type(ctx.server) ~= 'table'
        or type(ctx.server.Order_Company_Garrison_Trench) ~= 'function'
        or #forces.infantry == 0
    then
        return false
    end
    local idx = #forces.infantry
    local ok = pcall(ctx.server.Order_Company_Garrison_Trench, forces.infantry[idx], ctx.data.MyHQTrench)
    if ok then
        table.remove(forces.infantry, idx)
    end
    return ok
end

-- Combat handoff range (4200u, inside stock Distance_Combat=4500u, covering 3500-4000u British & 3200-3500u
-- German rifle ranges), close trench storming (1200u), and off-axis self-defense return-fire radius (3500u).
local ENGAGE_OBJECT_RANGE_SQ = 4200 * 4200
local SELF_DEFENSE_ENGAGE_RANGE_SQ = 3500 * 3500
local STORM_TRENCH_RANGE_SQ = 1200 * 1200
-- Matches enemy_commander_attackData.lua `axis_radius = 3600.0` for preferring defenders on the planned axis.
local AXIS_SECTOR_RADIUS_SQ = HQ_THREAT_RADIUS_SQ

local function infantry_target_priority(enemy)
    if not enemy.is_tank and not enemy.is_turret then
        return 1
    end
    return enemy.is_turret and 2 or 3
end

local function tank_target_priority(ctx, enemy, attacker_tags, split_tanks)
    if type(attacker_tags) == 'table' and attacker_tags.anti_infantry == true then
        record_trait_stat(ctx, 'tank_target_split', 'eligible')
        if split_tanks then
            record_trait_stat(ctx, 'tank_target_split', 'fired')
            return infantry_target_priority(enemy)
        end
    end
    if enemy.is_tank then
        return 1
    end
    return enemy.is_turret and 2 or 3
end

local function target_role_priority(ctx, enemy, attacker_role, attacker_tags, split_tanks)
    if attacker_role == 'tank' then
        return tank_target_priority(ctx, enemy, attacker_tags, split_tanks)
    end
    -- Infantry prioritize enemy infantry over tanks so rifles target trenches instead of bouncing off armor.
    return infantry_target_priority(enemy)
end

local function in_firing_range(ctx, attacker_ref, target_ref, d2, fallback_sq)
    local tm = traits_mod(ctx)
    local fallback_res = d2 <= fallback_sq
    if tm ~= nil and type(tm.is_target_in_firing_range) == 'function' then
        local has_api = type(ctx.server) == 'table'
            and type(ctx.server.Is_Target_Within_Company_Firing_Range) == 'function'
        if has_api then
            record_trait_stat(ctx, 'live_firing_range', 'eligible')
        end
        local use_live = trait_feature(ctx, 'live_firing_range')
        local res =
            tm.is_target_in_firing_range(ctx.server, attacker_ref, target_ref, d2, fallback_sq, use_live)
        if has_api and use_live and res ~= fallback_res then
            record_trait_stat(ctx, 'live_firing_range', 'fired')
        end
        return res
    end
    return fallback_res
end

local function off_axis_range_sq(axis)
    return axis.kind == 'HQ' and (1800 * 1800) or SELF_DEFENSE_ENGAGE_RANGE_SQ
end

local function candidate_target_priority(ctx, attacker_ref, e, axis, d2, attacker_role, attacker_tags)
    local ax_dx, ax_dy = e.x - axis.x, e.y - axis.y
    local on_axis = (ax_dx * ax_dx + ax_dy * ax_dy) <= AXIS_SECTOR_RADIUS_SQ
    local off_sq = off_axis_range_sq(axis)
    -- Never pull an advancing wave off-axis beyond its close self-defense radius even for long-range weapons.
    if not on_axis and d2 > off_sq then
        return nil
    end
    local range_sq = on_axis and ENGAGE_OBJECT_RANGE_SQ or off_sq
    if d2 > range_sq and not in_firing_range(ctx, attacker_ref, e.ref, d2, range_sq) then
        return nil
    end
    -- During breakthrough HQ pushes, infantry ignore turrets/spurs so rifles keep advancing or engage troops.
    if axis.kind == 'HQ' and attacker_role == 'infantry' and e.is_turret then
        return nil
    end
    local split_tanks = trait_feature(ctx, 'tank_target_split')
    local base = target_role_priority(ctx, e, attacker_role, attacker_tags, split_tanks)
    return on_axis and base or (base + 10)
end

local function nearest_visible_enemy(
    ctx,
    attacker_ref,
    cx,
    cy,
    axis,
    visible_refs,
    attacker_role,
    attacker_tags
)
    if cx == nil or cy == nil or type(visible_refs) ~= 'table' or #visible_refs == 0 then
        return nil, math.huge
    end
    local best, best_prio, best_d2 = nil, 99, math.huge
    for i = 1, #visible_refs do
        local e = visible_refs[i]
        local dx, dy = cx - e.x, cy - e.y
        local d2 = dx * dx + dy * dy
        local prio = candidate_target_priority(ctx, attacker_ref, e, axis, d2, attacker_role, attacker_tags)
        if prio ~= nil and (prio < best_prio or (prio == best_prio and d2 < best_d2)) then
            best, best_prio, best_d2 = e.ref, prio, d2
        end
    end
    return best, best_d2
end

local function nearest_stormable_enemy(cx, cy, visible_refs)
    if cx == nil or cy == nil or type(visible_refs) ~= 'table' or #visible_refs == 0 then
        return nil, math.huge
    end
    local best, best_d2 = nil, STORM_TRENCH_RANGE_SQ
    for i = 1, #visible_refs do
        local e = visible_refs[i]
        if not e.is_tank and not e.is_turret then
            local dx, dy = cx - e.x, cy - e.y
            local d2 = dx * dx + dy * dy
            if d2 <= best_d2 then
                best, best_d2 = e.ref, d2
            end
        end
    end
    return best, best_d2
end

local function ungarrison_company(ctx, ref)
    if type(ctx.defense) == 'table' and type(ctx.defense.ungarrison_if_occupied) == 'function' then
        ctx.defense.ungarrison_if_occupied(ctx, ref)
    end
end

local function company_health_fraction(game, ref, hp)
    if type(game.Get_Company_Max_Health) == 'function' then
        local ok_m, max_hp = pcall(game.Get_Company_Max_Health, ref)
        if ok_m and type(max_hp) == 'number' and max_hp > 0 then
            return hp / max_hp
        end
    end
    return hp <= 1.0 and hp or (hp / 100.0)
end

local function is_shattered_infantry(ctx, ref, role, retreat_frac)
    if role == 'tank' or type(ctx.game) ~= 'table' or type(ctx.game.Get_Company_Health) ~= 'function' then
        return false
    end
    local ok_h, hp = pcall(ctx.game.Get_Company_Health, ref)
    if not ok_h or type(hp) ~= 'number' or hp <= 0 then
        return false
    end
    return company_health_fraction(ctx.game, ref, hp) < (retreat_frac or 0.25)
end

local function is_flame_company(game, ref)
    local name = type(game.Get_Object_Type_Name) == 'function' and game.Get_Object_Type_Name(ref) or nil
    return type(name) == 'string' and string.find(string.upper(name), 'FLAME', 1, true) ~= nil
end

local function try_storm_occupied_trench(ctx, ref, tgt, d2, attacker_role)
    if
        attacker_role ~= 'infantry'
        or d2 > STORM_TRENCH_RANGE_SQ
        or type(ctx.game.Get_Trench_Occupied_By_Company) ~= 'function'
        or type(ctx.server.Order_Company_Garrison_Trench) ~= 'function'
        or is_flame_company(ctx.game, ref)
    then
        return false
    end
    local ok_t, trench = pcall(ctx.game.Get_Trench_Occupied_By_Company, tgt)
    if not ok_t or trench == nil or ctx.game.Is_Object_Valid(trench) ~= true then
        return false
    end
    local ok_cur, cur_tr = pcall(ctx.game.Get_Trench_Occupied_By_Company, ref)
    if ok_cur and cur_tr == trench then
        return true
    end
    ungarrison_company(ctx, ref)
    local ok_g, res_g = pcall(ctx.server.Order_Company_Garrison_Trench, ref, trench)
    return ok_g and res_g ~= false
end

local function is_overwatch_infantry(profile, tags)
    return profile ~= nil
        and (
            profile.class == 'fire_support'
            or profile.wave_slot == 'overwatch'
            or (tags and tags.overwatch == true)
        )
end

local function can_storm_trench(ctx, attacker_role, profile, tags)
    if attacker_role ~= 'infantry' or (type(tags) == 'table' and tags.flamethrower == true) then
        return false
    end
    if is_overwatch_infantry(profile, tags) then
        record_trait_stat(ctx, 'fire_support_overwatch', 'eligible')
        if trait_feature(ctx, 'fire_support_overwatch') then
            record_trait_stat(ctx, 'fire_support_overwatch', 'fired')
            return false
        end
    end
    return true
end

local function order_wave_company(ctx, entry, axis, visible_refs, attacker_role, profile)
    local ref = entry.ref
    local tags = profile and profile.tags or nil
    clear_company_behaviors(ctx.data, ref)
    local tgt, d2 = nearest_visible_enemy(ctx, ref, entry.x, entry.y, axis, visible_refs, attacker_role, tags)
    -- Keep storm-trench eligibility independent of rifle firing-range checks on nearby occupied trenches
    -- for non-overwatch, non-flamethrower infantry. When `fire_support_overwatch` is active, fire-support
    -- weapons companies never abandon standoff fire to storm into weak trench melee.
    if can_storm_trench(ctx, attacker_role, profile, tags) then
        local storm_tgt, storm_d2 = tgt, d2
        if storm_tgt == nil or storm_d2 > STORM_TRENCH_RANGE_SQ then
            storm_tgt, storm_d2 = nearest_stormable_enemy(entry.x, entry.y, visible_refs)
        end
        if storm_tgt ~= nil and try_storm_occupied_trench(ctx, ref, storm_tgt, storm_d2, attacker_role) then
            return true, true, true
        end
    end
    if tgt ~= nil and type(ctx.server.Order_Company_With_Target_Object) == 'function' then
        ungarrison_company(ctx, ref)
        local ok_a, res_a = pcall(ctx.server.Order_Company_With_Target_Object, ref, 'Attack', tgt)
        if ok_a and res_a ~= false then
            return true, true, false
        end
    end
    return issue_ground_move(ctx, ref, axis.x, axis.y), false, false
end

local function is_exposed_forward(ctx, ref, hqx, hqy, axis)
    if type(axis) ~= 'table' or type(axis.x) ~= 'number' or type(axis.y) ~= 'number' then
        return false
    end
    local cx, cy = obj_pos(ctx.game, ref, ctx.defense)
    if cx == nil or cy == nil then
        return false
    end
    local dax, day = cx - axis.x, cy - axis.y
    local dhx, dhy = cx - hqx, cy - hqy
    local d_axis2 = dax * dax + day * day
    local d_hq2 = dhx * dhx + dhy * dhy
    if d_axis2 > AXIS_SECTOR_RADIUS_SQ and d_axis2 >= d_hq2 then
        return false
    end
    if type(ctx.game.Get_Trench_Occupied_By_Company) == 'function' then
        local ok_t, tr = pcall(ctx.game.Get_Trench_Occupied_By_Company, ref)
        if ok_t and tr ~= nil and d_hq2 < d_axis2 then
            return false
        end
    end
    return true
end

local function pull_company_to_cover(ctx, ref, hqx, hqy)
    clear_company_behaviors(ctx.data, ref)
    local role = company_role(ctx.game, ctx.data, ref, ctx.defense)
    if
        role == 'infantry'
        and type(ctx.data) == 'table'
        and ctx.data.MyHQTrench ~= nil
        and type(ctx.server) == 'table'
        and type(ctx.server.Order_Company_Garrison_Trench) == 'function'
    then
        local ok_g, res_g = pcall(ctx.server.Order_Company_Garrison_Trench, ref, ctx.data.MyHQTrench)
        if ok_g and res_g ~= false then
            return true
        end
    end
    return issue_ground_move(ctx, ref, hqx, hqy)
end

local function should_pull_company(ctx, ref, hqx, hqy, active_ids, axis)
    if
        type(active_ids) == 'table'
        and type(ctx.game) == 'table'
        and type(ctx.game.Get_Object_ID) == 'function'
    then
        local id = ctx.game.Get_Object_ID(ref)
        if type(id) == 'number' and active_ids[id] == true then
            return true
        end
    end
    return is_exposed_forward(ctx, ref, hqx, hqy, axis)
end

---Pull back active-wave and forward-exposed companies out of enemy rifle range toward HQ/rear cover.
---@param ctx table
---@param forces table
---@param active_ids table<integer, boolean>?
---@param axis table?
---@return integer
function M.execute_call_off_hold(ctx, forces, active_ids, axis)
    local has_active = type(active_ids) == 'table' and next(active_ids) ~= nil
    local has_axis = type(axis) == 'table' and type(axis.x) == 'number' and type(axis.y) == 'number'
    if not has_active and not has_axis then
        return 0
    end
    local pulled = 0
    local hqx, hqy = forces.hq_x or 0, forces.hq_y or 0
    local all = collect_ground_refs(forces)
    for i = 1, #all do
        local ref = all[i]
        if
            should_pull_company(ctx, ref, hqx, hqy, active_ids, axis)
            and pull_company_to_cover(ctx, ref, hqx, hqy)
        then
            pulled = pulled + 1
        end
    end
    return pulled
end

local function valid_wave_inputs(ctx, companies, axis, min_wave)
    return type(companies) == 'table'
        and #companies >= min_wave
        and type(axis) == 'table'
        and type(axis.x) == 'number'
        and type(axis.y) == 'number'
        and type(ctx.server) == 'table'
        and type(ctx.server.Order_Company_With_Target_Position) == 'function'
end

local function safe_object_id(game, ref)
    if type(game) == 'table' and type(game.Get_Object_ID) == 'function' then
        return game.Get_Object_ID(ref)
    end
    return nil
end

---Count healthy (non-shattered) infantry companies so zombie <25% companies cannot trigger
---false HOLD_REBUILD exits or stall attacks while awaiting Retreat_Company pop release.
---@param ctx table
---@param forces table
---@param retreat_frac number?
---@return integer
function M.count_healthy_infantry(ctx, forces, retreat_frac)
    local n = 0
    local inf = type(forces) == 'table' and forces.infantry or {}
    for i = 1, #inf do
        if not is_shattered_infantry(ctx, inf[i], 'infantry', retreat_frac) then
            n = n + 1
        end
    end
    return n
end

local function retreat_shattered_company(ctx, ref, hq_pos)
    clear_company_behaviors(ctx.data, ref)
    if type(ctx.server) == 'table' and type(ctx.server.Retreat_Company) == 'function' then
        -- Match stock OffenseManager: exit any occupied trench before releasing pop via Retreat_Company.
        ungarrison_company(ctx, ref)
        local ok = pcall(ctx.server.Retreat_Company, ref)
        return ok
    elseif type(hq_pos) == 'table' then
        return issue_ground_move(ctx, ref, hq_pos.x, hq_pos.y)
    end
    return false
end

---Retreat shattered (<retreat_frac) infantry companies across all attack phases (including HOLD_REBUILD
---and WAIT_WAVE) and remove them from `forces.infantry` so subsequent call-off or wave orders in the
---same tick never overwrite `Retreat_Company`.
---@param ctx table
---@param forces table
---@param retreat_frac number?
---@return integer
function M.retreat_shattered_infantry(ctx, forces, retreat_frac)
    local retreated = 0
    local inf = type(forces) == 'table' and forces.infantry or nil
    if type(inf) ~= 'table' then
        return 0
    end
    local hq_pos = { x = forces.hq_x or 0, y = forces.hq_y or 0 }
    local kept = {}
    for i = 1, #inf do
        local ref = inf[i]
        if is_shattered_infantry(ctx, ref, 'infantry', retreat_frac) then
            if retreat_shattered_company(ctx, ref, hq_pos) then
                retreated = retreated + 1
            else
                kept[#kept + 1] = ref
            end
        else
            kept[#kept + 1] = ref
        end
    end
    forces.infantry = kept
    return retreated
end

local function dispatch_wave_member(ctx, entry, axis, visible_refs, hq_pos, retreat_frac)
    local ref = entry.ref
    local profile = entry.profile or company_profile(ctx, ref)
    local role = (profile and profile.role) or company_role(ctx.game, ctx.data, ref, ctx.defense)
    if is_shattered_infantry(ctx, ref, role, retreat_frac) then
        retreat_shattered_company(ctx, ref, hq_pos)
        return false, nil, false, false
    end
    local ok_send, engaged, stormed = order_wave_company(ctx, entry, axis, visible_refs, role, profile)
    if not ok_send then
        return false, nil, false, false
    end
    return true, safe_object_id(ctx.game, ref), engaged, stormed
end

local function has_region_bit(mask, bit_index)
    if type(mask) ~= 'number' or type(bit_index) ~= 'number' or bit_index < 0 or bit_index > 31 then
        return false
    end
    local u = mask < 0 and (mask + 4294967296) or mask
    return (math.floor(u / (2 ^ bit_index)) % 2) == 1
end

---Discover terrain region bit indices for `Region_Water_00` and `Region_Cover_00` once per battle.
---@param game table?
---@return { water: integer?, cover: integer? }
function M.discover_ground_bits(game)
    local bits = {}
    if type(game) ~= 'table' or type(game.Get_Terrain_Region_Name) ~= 'function' then
        return bits
    end
    for i = 0, 31 do
        local ok, name = pcall(game.Get_Terrain_Region_Name, i)
        if ok and name == 'Region_Water_00' then
            bits.water = i
        elseif ok and name == 'Region_Cover_00' then
            bits.cover = i
        end
    end
    return bits
end

local function has_ground_bits(bits)
    return type(bits) == 'table' and (bits.water ~= nil or bits.cover ~= nil)
end

local function valid_segment_coords(x1, y1, x2, y2)
    return type(x1) == 'number' and type(y1) == 'number' and type(x2) == 'number' and type(y2) == 'number'
end

local function count_point_ground(game, bits, sx, sy)
    local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, sx, sy)
    if not ok or type(mask) ~= 'number' then
        return 0, 0
    end
    local w = (bits.water ~= nil and has_region_bit(mask, bits.water)) and 1 or 0
    local c = (bits.cover ~= nil and has_region_bit(mask, bits.cover)) and 1 or 0
    return w, c
end

---Sample 5 interior points along `(x1, y1) -> (x2, y2)` and return `(water_frac, cover_frac)` in `[0, 1]`.
---@param game table?
---@param bits table?
---@param x1 number?
---@param y1 number?
---@param x2 number?
---@param y2 number?
---@return number, number
function M.sample_segment_ground(game, bits, x1, y1, x2, y2)
    if
        type(game) ~= 'table'
        or not has_ground_bits(bits)
        or type(game.Get_Terrain_Region_Bits_At_Location) ~= 'function'
        or not valid_segment_coords(x1, y1, x2, y2)
    then
        return 0, 0
    end
    local water_n, cover_n = 0, 0
    for s = 1, 5 do
        local t = s / 6.0
        local dw, dc = count_point_ground(game, bits, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
        water_n, cover_n = water_n + dw, cover_n + dc
    end
    return water_n / 5.0, cover_n / 5.0
end

local function is_revealed_anchor(e, rule)
    if not e or e.destroyed == true or type(rule.is_anchor_work) ~= 'function' then
        return false
    end
    local kind, revealed = rule.classify_object(e.type_name)
    return revealed == true and rule.is_anchor_work(kind)
end

-- Stock Muddy_Terrain_Region_Aura_Effect_Generator checks ExcludedStates on SourcePlayer
-- (EnvironmentPlayer), which never receives StrategicWeatherSeasonWinter in stock/0.22
-- (only Human/Skirmish players do), so winter water still slows until winter-ground XML lands.
local function is_water_frozen(game)
    if type(game) ~= 'table' or type(game.Get_Environment_Player) ~= 'function' then
        return false
    end
    local ok, env_player = pcall(game.Get_Environment_Player)
    return ok and env_player ~= nil and in_state(game, env_player, 'StrategicWeatherSeasonWinter')
end

---Annotate up to `MAX_ANNOTATED_ANCHORS` revealed anchor works with approach water/cover fractions
---(zeroes water only when EnvironmentPlayer freezes the mud aura; keeps cover; no-op on dry maps).
---@param game table?
---@param bits table?
---@param enemies table[]
---@param from_x number?
---@param from_y number?
---@param rule table?
function M.annotate_work_ground(game, bits, enemies, from_x, from_y, rule)
    if not has_ground_bits(bits) or type(rule) ~= 'table' or type(enemies) ~= 'table' then
        return
    end
    local frozen = is_water_frozen(game)
    local annotated = 0
    for i = 1, #enemies do
        if annotated >= MAX_ANNOTATED_ANCHORS then
            break
        end
        local e = enemies[i]
        if is_revealed_anchor(e, rule) then
            local wf, cf = M.sample_segment_ground(game, bits, from_x, from_y, e.x, e.y)
            e.approach_water_frac = (not frozen and wf > 0) and wf or nil
            e.approach_cover_frac = cf > 0 and cf or nil
            annotated = annotated + 1
        end
    end
end

local function is_rain_slow_active(game, ai_player)
    if ai_player == nil then
        return false
    end
    for i = 1, #RAIN_SLOW_STATES do
        if in_state(game, ai_player, RAIN_SLOW_STATES[i]) then
            return true
        end
    end
    return false
end

local function point_in_water(game, bits, ref, defense)
    if
        type(bits) ~= 'table'
        or bits.water == nil
        or type(game.Get_Terrain_Region_Bits_At_Location) ~= 'function'
    then
        return false
    end
    local cx, cy = obj_pos(game, ref, defense)
    if cx == nil or cy == nil then
        return false
    end
    local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, cx, cy)
    return ok and type(mask) == 'number' and has_region_bit(mask, bits.water)
end

local function count_vanguard_water(game, list, all, sample_n, bits, defense, rain)
    local in_wat, mud_n = 0, 0
    for i = 1, sample_n do
        local ref = list and list[i].ref or all[i]
        if point_in_water(game, bits, ref, defense) then
            in_wat = in_wat + 1
        end
        if not rain and in_state(game, ref, 'MuddyGroundSlow') then
            mud_n = mud_n + 1
        end
    end
    return in_wat, mud_n
end

local function check_vanguard_water_state(game, forces, axis, bits, defense, rain)
    if type(forces) ~= 'table' then
        return false, false
    end
    local all = collect_ground_refs(forces)
    if #all == 0 then
        return false, false
    end
    local list = (type(axis) == 'table' and type(axis.x) == 'number' and type(axis.y) == 'number')
            and sort_companies_by_axis(game, all, axis, defense)
        or nil
    local sample_n = math.min(3, #all)
    local in_wat, mud_n = count_vanguard_water(game, list, all, sample_n, bits, defense, rain)
    local van_wat = in_wat > 0 and in_wat * 2 >= sample_n
    local slowed = van_wat or (mud_n > 0 and mud_n * 2 >= sample_n)
    return van_wat, slowed
end

local function sample_axis_ground(game, bits, forces, axis, wave_x, wave_y)
    if type(axis) ~= 'table' then
        return 0, 0
    end
    local sx = wave_x or (type(forces) == 'table' and forces.hq_x) or nil
    local sy = wave_y or (type(forces) == 'table' and forces.hq_y) or nil
    return M.sample_segment_ground(game, bits, sx, sy, axis.x, axis.y)
end

---Collect plain ground/weather movement context (`rain`, `wave_slowed`, `vanguard_in_water`,
---`water_frac`, `cover_frac`) for speed-aware barrage timing and stall budgets (returns `nil`
---when dry and clear; zeroes water during Winter freeze while keeping cover; never promotes
---dry-ground Rainy Season `MuddyGroundSlow` to `Region_Water_00`).
---@param game table?
---@param data table?
---@param forces table?
---@param axis table?
---@param bits table?
---@param defense table?
---@param wave_x number?
---@param wave_y number?
---@return table?
function M.collect_ground_context(game, data, forces, axis, bits, defense, wave_x, wave_y)
    if type(game) ~= 'table' or type(data) ~= 'table' then
        return nil
    end
    local frozen = is_water_frozen(game)
    local rain = is_rain_slow_active(game, data.AIPlayer)
    local van_wat, wave_slowed = false, false
    if not frozen then
        van_wat, wave_slowed = check_vanguard_water_state(game, forces, axis, bits, defense, rain)
    end
    local wf, cf = sample_axis_ground(game, bits, forces, axis, wave_x, wave_y)
    if frozen then
        wf = 0
    end
    if not rain and not wave_slowed and wf <= 0 and cf <= 0 then
        return nil
    end
    return {
        rain = true_or_nil(rain),
        wave_slowed = true_or_nil(wave_slowed),
        vanguard_in_water = true_or_nil(van_wat),
        water_frac = wf > 0 and wf or nil,
        cover_frac = cf > 0 and cf or nil,
    }
end

local function is_company_garrisoned(game, ref)
    if type(game) ~= 'table' or type(game.Get_Trench_Occupied_By_Company) ~= 'function' then
        return false
    end
    local ok, tr = pcall(game.Get_Trench_Occupied_By_Company, ref)
    return ok and tr ~= nil and game.Is_Object_Valid(tr) == true
end

local function has_rifle_fire_target(ctx, ref, visible_refs)
    if type(visible_refs) ~= 'table' or #visible_refs == 0 then
        return false
    end
    local cx, cy = obj_pos(ctx.game, ref, ctx.defense)
    if cx == nil or cy == nil then
        return false
    end
    for i = 1, #visible_refs do
        local e = visible_refs[i]
        local dx, dy = cx - e.x, cy - e.y
        local d2 = dx * dx + dy * dy
        if in_firing_range(ctx, ref, e.ref, d2, SELF_DEFENSE_ENGAGE_RANGE_SQ) then
            return true
        end
    end
    return false
end

local function should_hold_garrisoned_overwatch(ctx, ref, profile)
    if is_overwatch_infantry(profile, profile.tags) then
        record_trait_stat(ctx, 'fire_support_overwatch', 'eligible')
        if trait_feature(ctx, 'fire_support_overwatch') then
            record_trait_stat(ctx, 'fire_support_overwatch', 'fired')
            return true
        end
    end
    local tm = traits_mod(ctx)
    if
        tm ~= nil
        and type(tm.is_sniper_active) == 'function'
        and tm.is_sniper_active(ctx.game, ctx.data, ref, profile)
    then
        record_trait_stat(ctx, 'sniper_overwatch', 'eligible')
        if trait_feature(ctx, 'sniper_overwatch') then
            record_trait_stat(ctx, 'sniper_overwatch', 'fired')
            return true
        end
    end
    return false
end

local function should_hold_from_assault(ctx, ref, profile, visible_refs)
    if profile == nil then
        return false
    end
    if profile.role == 'tank' then
        if profile.wave_slot == 'overwatch' or profile.tags.flak_aa == true then
            record_trait_stat(ctx, 'flak_overwatch', 'eligible')
            if trait_feature(ctx, 'flak_overwatch') then
                record_trait_stat(ctx, 'flak_overwatch', 'fired')
                return true
            end
        end
        return false
    end
    if profile.role ~= 'infantry' then
        return true
    end
    -- Only hold garrisoned overwatch infantry that already have an enemy within live direct-fire range
    -- (never silently skip open-ground moving units, which would leave stale MoveToLocation orders active,
    -- and never bench rear-trench snipers out of rifle range).
    if not is_company_garrisoned(ctx.game, ref) or not has_rifle_fire_target(ctx, ref, visible_refs) then
        return false
    end
    return should_hold_garrisoned_overwatch(ctx, ref, profile)
end

local function specialist_dist_bias(ctx, profile, axis, dist, has_crusher_tank)
    if
        not has_crusher_tank
        and axis.has_wire == true
        and (profile.wave_slot == 'lead_wire' or profile.tags.wire_cutter == true)
    then
        record_trait_stat(ctx, 'pioneer_lead_wire', 'eligible')
        if trait_feature(ctx, 'pioneer_lead_wire') then
            record_trait_stat(ctx, 'pioneer_lead_wire', 'fired')
            return -1200
        end
    end
    local is_storm = profile.wave_slot == 'lead_assault' or profile.tags.storm == true
    if is_storm and (profile.tags.flamethrower ~= true or dist <= 1800) then
        record_trait_stat(ctx, 'storm_lead_assault', 'eligible')
        if trait_feature(ctx, 'storm_lead_assault') then
            record_trait_stat(ctx, 'storm_lead_assault', 'fired')
            return -900
        end
    end
    if axis.smoked == true and profile.tags.smoke_screen == true then
        record_trait_stat(ctx, 'canadian_smoke_wave', 'eligible')
        if trait_feature(ctx, 'canadian_smoke_wave') then
            record_trait_stat(ctx, 'canadian_smoke_wave', 'fired')
            return -800
        end
    end
    return 0
end

local function reserve_dist_bias(ctx, profile)
    if profile.wave_slot == 'reserve_trench' or profile.tags.trench_arty_resist == true then
        record_trait_stat(ctx, 'australian_trench_hold', 'eligible')
        if trait_feature(ctx, 'australian_trench_hold') then
            record_trait_stat(ctx, 'australian_trench_hold', 'fired')
            return 1200
        end
    end
    if
        profile.class == 'fire_support'
        or profile.wave_slot == 'overwatch'
        or profile.tags.overwatch == true
    then
        record_trait_stat(ctx, 'fire_support_overwatch', 'eligible')
        if trait_feature(ctx, 'fire_support_overwatch') then
            record_trait_stat(ctx, 'fire_support_overwatch', 'fired')
            return 900
        end
    end
    return 0
end

local function infantry_eff_dist(ctx, ref, profile, axis, d2, has_crusher_tank, visible_refs)
    local dist = d2 < math.huge and math.sqrt(d2) or math.huge
    if profile == nil or dist == math.huge then
        return dist
    end
    -- Never pull a company already firing from trench cover ahead of idle assault units.
    local cover_pen = (is_company_garrisoned(ctx.game, ref) and has_rifle_fire_target(ctx, ref, visible_refs))
            and 2000
        or 0
    local bias = specialist_dist_bias(ctx, profile, axis, dist, has_crusher_tank)
    if bias == 0 then
        bias = reserve_dist_bias(ctx, profile)
    end
    return dist + cover_pen + bias
end

local function sort_infantry_by_traits(ctx, infantry, axis, has_crusher_tank, visible_refs)
    local scored = sort_companies_by_axis(ctx.game, infantry, axis, ctx.defense)
    for i = 1, #scored do
        local p = company_profile(ctx, scored[i].ref)
        scored[i].profile = p
        scored[i].eff_dist =
            infantry_eff_dist(ctx, scored[i].ref, p, axis, scored[i].d2, has_crusher_tank, visible_refs)
    end
    table.sort(scored, function(a, b)
        if a.eff_dist ~= b.eff_dist then
            return a.eff_dist < b.eff_dist
        end
        return a.d2 < b.d2
    end)
    return scored
end

local function partition_wave_forces(ctx, companies, visible_refs)
    local tanks, infantry = {}, {}
    for i = 1, #companies do
        local ref = companies[i]
        local profile = company_profile(ctx, ref)
        local role = (profile and profile.role) or company_role(ctx.game, ctx.data, ref, ctx.defense)
        if not should_hold_from_assault(ctx, ref, profile, visible_refs) then
            if role == 'tank' then
                tanks[#tanks + 1] = ref
            elseif role == 'infantry' then
                infantry[#infantry + 1] = ref
            end
        end
    end
    return tanks, infantry
end

local function has_wire_crusher_tank(ordered_tanks)
    for i = 1, #ordered_tanks do
        local p = ordered_tanks[i].profile
        if p == nil or type(p.tags) ~= 'table' or p.tags.wire_crusher ~= false then
            return true
        end
    end
    return false
end

---Launch a synchronized multi-company assault wave using the closest healthy companies to `axis`
---(pulls back shattered infantry below `retreat_frac`, clears stock ControlArea trench-sitting
---behaviors, ungarrisons, engages role-matched spotted enemies, and orders `MoveToLocation`).
---@param ctx table
---@param companies table[]
---@param axis table
---@param min_wave integer
---@param max_wave integer
---@param visible_refs table[]?
---@param hq_pos table?
---@param retreat_frac number?
---@return integer, table<integer, boolean>, integer, integer
function M.execute_wave(ctx, companies, axis, min_wave, max_wave, visible_refs, hq_pos, retreat_frac)
    local sent_ids = {}
    if not valid_wave_inputs(ctx, companies, axis, min_wave) then
        return 0, sent_ids, 0, 0
    end
    local tanks, infantry = partition_wave_forces(ctx, companies, visible_refs)
    -- Spearhead with wire-crushing tanks first, then specialist-ordered infantry
    -- (wire cutters -> storm/raiders -> line -> trench holders).
    local ordered = sort_companies_by_axis(ctx.game, tanks, axis, ctx.defense)
    for i = 1, #ordered do
        ordered[i].profile = company_profile(ctx, ordered[i].ref)
    end
    local inf_scored =
        sort_infantry_by_traits(ctx, infantry, axis, has_wire_crusher_tank(ordered), visible_refs)
    for i = 1, #inf_scored do
        ordered[#ordered + 1] = inf_scored[i]
    end
    local sent, engaged, stormed = 0, 0, 0
    for i = 1, #ordered do
        if sent >= max_wave then
            break
        end
        local ok_send, id, eng, stm =
            dispatch_wave_member(ctx, ordered[i], axis, visible_refs, hq_pos, retreat_frac)
        if ok_send then
            sent = sent + 1
            if eng then
                engaged = engaged + 1
            end
            if stm then
                stormed = stormed + 1
            end
            if type(id) == 'number' then
                sent_ids[id] = true
            end
        end
    end
    return sent, sent_ids, engaged, stormed
end

return M
