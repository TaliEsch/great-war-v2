-- Shared build-17044257 offline engine mocks for non-caching
-- Sandbox:restricted_require, strict ObjectStateIndexType validation, and
-- tactical AI engine contracts.
-- Pure Lua 5.1 (no host IO or loaders; callers pass chunk loaders).

local M = {}

local function noop() end

---Wrap a loader function with Petroglyph Sandbox:restricted_require semantics
---(pglua/Utils/Sandbox.lua:423-438): re-executes on every call without caching.
---@param loader fun(name: string): any
---@return fun(name: string): any
---@return { calls: table<string, integer>, total: integer }
function M.non_caching_require(loader)
    local stats = { calls = {}, total = 0 }
    local function req(name)
        stats.calls[name] = (stats.calls[name] or 0) + 1
        stats.total = stats.total + 1
        return loader(name)
    end
    return req, stats
end

---Build a chunk-loader-backed non-caching `require` matching build-17044257
---`pglua/Utils/Sandbox.lua:423-438`: re-executes the chunk on every call,
---never consults `package.loaded`, and returns `true` when the chunk yields `nil`.
---@param load_chunk fun(path: string): function?, string?
---@param roots string|string[]|nil
---@param overrides table<string, any>|nil
---@return fun(name: string): any
---@return { calls: table<string, integer>, total: integer }
function M.make_sandbox_require(load_chunk, roots, overrides)
    local search_roots
    if type(roots) == 'table' then
        search_roots = roots
    elseif type(roots) == 'string' then
        search_roots = { roots }
    else
        search_roots = { 'mod/Data/luaversions/current/lua/' }
    end
    local function loader(name)
        if type(overrides) == 'table' and overrides[name] ~= nil then
            local ov = overrides[name]
            if type(ov) == 'function' then
                return ov(name)
            end
            return ov
        end
        local rel = tostring(name):gsub('%.', '/') .. '.lua'
        local chunk, last_err
        for i = 1, #search_roots do
            local root = search_roots[i]
            if type(root) == 'string' then
                if root:sub(-1) ~= '/' then
                    root = root .. '/'
                end
                local c, err = load_chunk(root .. rel)
                if c then
                    chunk = c
                    break
                end
                last_err = err
            end
        end
        if not chunk then
            error('sandbox require failed for ' .. tostring(name) .. ': ' .. tostring(last_err), 2)
        end
        local res = chunk()
        if res == nil then
            return true
        end
        return res
    end
    return M.non_caching_require(loader)
end

local function make_asset_box(list)
    return {
        items = list,
        GetObjects = function(self)
            return self.items
        end,
        Count = function(self)
            return #self.items
        end,
    }
end

---Build-17044257 ObjectStateIndexType allowlist for mod-used state queries.
---Unknown names (e.g. `'Armor_Tank'`, seen in P233d) trigger an engine
---`EnumConverterClass::Parse_Single_Enum_Value` assert every call, so offline
---mocks must refuse them loudly.
M.VALID_OBJECT_STATES = {
    Dead = true,
    Damaged = true,
    CanGarrison = true,
    ReinforcementSpawnMagnet = true,
    -- Additive mod state from mod/Data/XML/V2_HeldGroundState.xml (IsRefCounted=false; default replication).
    V2_HeldGroundNoBuild = true,
    IsInBrush = true,
    IsDeployed = true,
    BarrageInProgress = true,
    CombatAbilityInUse = true,
    UnderSuppression = true,
    InGasAttack = true,
    EnemyCaptureInProgress = true,
    DangerTrench = true,
    BlocksUndermine = true,
    HeadQuarters = true,
    ScoreTrackCapturePoint = true,
    ScoreTrackCapturePointHQ = true,
    CoverRegionDamageReduction = true,
    InCoverRegion = true,
    MuddyGroundSlow = true,
    TacticalRainAircraftLockout = true,
    TacticalHeavyFogLockout = true,
    HeavyStormsArtilleryBlock = true,
    TacticalMuddyGround = true,
    TacticalArtilleryDamageReduced = true,
    TacticalMovementSpeedDecrease = true,
    RegionEventRainySeason = true,
    StrategicWeatherSeasonWinter = true,
    TacticalFOWRevealRangeDecrease = true,
    BlizzardFOWRevealRangeDecrease = true,
    PlayerSurrendered = true,
    PlayerLost = true,
    InfantryBreaking = true,
    IsSurrendering = true,
    IsWithdrawing = true,
    TECH_MECH_OrdersSmokeRounds = true,
    TECH_INFCOM_FlameWarfare = true,
    TECH_AIRSUP_FlightTech_2 = true,
    TECH_MECH_GasShells = true,
    TECH_AIRSUP_FlightTech_1 = true,
    TECH_AIRSUP_MissionBalloon = true,
    TECH_AIRSUP_MissionHarrass = true,
    TECH_AIRSUP_InterrupterGear = true,
    TECH_MECH_OrdersRollingBarrage = true,
    TECH_MECH_AdvArtillery_1 = true,
    TECH_MECH_MobileArty_3 = true,
    TECH_MECH_TimedExplShells = true,
    TECH_TWAR_IndirectWeapon_1 = true,
    TECH_TWAR_IndirectWeapon_3 = true,
    TECH_TWAR_AutoWeapons_3 = true,
    TECH_TWAR_StagingArea_1 = true,
    TECH_TWAR_GasWeaponry_1 = true,
    TECH_TWAR_GasWeaponry_2 = true,
    TECH_TWAR_GasWeaponry_3 = true,
    TECH_TWAR_DeathFromBelow = true,
    TECH_TWAR_TrenchEngineer_1 = true,
    TECH_TWAR_TrenchEngineer_2 = true,
    AR_TYPE_TANK_SPECIAL = true,
    AR_TYPE_TANK_HEAVY = true,
    AR_TYPE_TANK_LIGHT = true,
    AR_TYPE_ARTILLERY_HEAVY = true,
    AR_TYPE_ARTILLERY_LIGHT = true,
    AR_TYPE_AIRCRAFT = true,
    AirPatrolCompany = true,
    ScoreTrackAircraft = true,
    AR_TYPE_ELITE_INFANTRY = true,
    AR_TYPE_CONSCRIPT_INFANTRY = true,
    AR_TYPE_INFANTRY = true,
    WeatherEffectsImmune = true,
    Australian = true,
    Canadian = true,
    Indian = true,
    SniperAbilityActive = true,
    AllowSniper = true,
}

---Assert that `state_name` is a known build-17044257 `ObjectStateIndexType` name.
---Matches build-17044257 `EnumConverterClass::Parse_Single_Enum_Value` refusal (P233d).
---@param state_name any
function M.assert_valid_object_state(state_name)
    if type(state_name) ~= 'string' or M.VALID_OBJECT_STATES[state_name] ~= true then
        error('unknown ObjectStateIndexType: ' .. tostring(state_name), 2)
    end
end

local function read_object_state(obj, state_name)
    M.assert_valid_object_state(state_name)
    -- Build 17044257 returns nil (NOT false) when an object state is unset (catches P220d ~= false bug).
    if type(obj) ~= 'table' then
        return nil
    end
    if type(obj.states) == 'table' and obj.states[state_name] ~= nil then
        return obj.states[state_name]
    end
    if state_name == 'Dead' and obj.dead == true then
        return true
    end
    if state_name == 'IsInBrush' and obj.in_brush == true then
        return true
    end
    if state_name == 'BarrageInProgress' and obj.busy == true then
        return true
    end
    return nil
end

---Attach minimal Petroglyph timer methods (`Create_Timer`/`Start_Timer`/`Is_Timer_Active`/`Stop_Timer`)
---onto a mock `PGGame` table.
---@param game table
---@return table
function M.attach_timer_api(game)
    game.Create_Timer = function()
        return { active = false }
    end
    game.Start_Timer = function(timer)
        timer.active = true
    end
    game.Is_Timer_Active = function(timer)
        return type(timer) == 'table' and timer.active == true
    end
    game.Stop_Timer = function(timer)
        if type(timer) == 'table' then
            timer.active = false
        end
    end
    return game
end

---Wire a `tactical_world` mock and stock manager stubs into a sandbox environment,
---using non-caching `restricted_require` for `mod/` scripts.
---@param env table
---@param world table
---@param load_module fun(name: string): any
---@param scout_hook fun()?
---@return table
---@return table
function M.bind_tactical_env(env, world, load_module, scout_hook)
    env.PGGame = world.game
    env.PGServer = world.server
    env.Misc = { IsObjectValid = world.game.Is_Object_Valid }
    env.AIData = world.data
    env.InitializeAI = noop
    env.LoadGameplayData = noop
    env.PreBattleManager = {
        PurchaseTrenches = function()
            return 0
        end,
        Supplement = function()
            return 0
        end,
    }
    env.OffenseManager = {
        Init = noop,
        Director = noop,
        ScoutCheck = scout_hook or noop,
        CoordinateAttackers = noop,
    }
    env.DefenseManager = { AllocateDefenses = noop, AllocateTrenches = noop }
    env.AbilityManager = { LaunchAirMission = noop, RequestArtillery = noop }
    local req, req_stats = M.non_caching_require(function(name)
        if name == 'AI.TGWAI' then
            return true
        end
        return load_module(name)
    end)
    env.require = req
    world.require_stats = req_stats
    return env, req_stats
end

local function build_tactical_pg_game(world, opts)
    local game = {
        Get_Is_Campaign = function()
            return opts.is_campaign == true
        end,
        Is_Object_Valid = function(obj)
            return type(obj) == 'table' and obj.id ~= nil and obj.destroyed ~= true
        end,
        Get_Object_ID = function(obj)
            if type(obj) ~= 'table' or obj.destroyed == true then
                error('Get_Object_ID called on invalid handle', 2)
            end
            return obj.id
        end,
        Get_Object_Owner_Player = function(obj)
            return type(obj) == 'table' and obj.owner or nil
        end,
        Get_Player_Faction = function(player)
            return player == world.ai_player and 'Faction2' or 'Faction1'
        end,
        Get_Object_Type_Name = function(obj)
            return type(obj) == 'table' and obj.kind or ''
        end,
        Get_Object_Classification = function(obj)
            if type(obj) ~= 'table' then
                return ''
            end
            if obj.class then
                return obj.class
            end
            local up = string.upper(tostring(obj.kind or ''))
            if string.find(up, 'COMPANY', 1, true) then
                return 'Company'
            end
            return 'Building'
        end,
        Get_Object_X = function(obj)
            return type(obj) == 'table' and obj.x or nil
        end,
        Get_Object_Y = function(obj)
            return type(obj) == 'table' and obj.y or nil
        end,
        Get_Object_Facing = function(obj)
            return type(obj) == 'table' and (obj.facing or 90) or 90
        end,
        Get_Player_Currency = function()
            return world.supply
        end,
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'InfantryCompanyCount' then
                local alive = 0
                for i = 1, #world.owned_companies do
                    if world.owned_companies[i].destroyed ~= true then
                        alive = alive + 1
                    end
                end
                return alive
            end
            return world.attributes[attr] or 0
        end,
        Get_Company_From_Object = function(obj)
            return obj
        end,
        Get_Company_Health = function(obj)
            if type(obj) ~= 'table' or obj.destroyed == true then
                return nil
            end
            return obj.hp
        end,
        Is_Object_In_State = read_object_state,
        Is_Object_State_String_Valid = function(state_name)
            return type(state_name) == 'string' and M.VALID_OBJECT_STATES[state_name] == true
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Collect_Player_Objects = function(set, player)
            for i = 1, #world.all_objects do
                local o = world.all_objects[i]
                if o.destroyed ~= true and o.owner == player then
                    set[#set + 1] = o
                end
            end
        end,
        Collect_Objects_By_Classification = function(set, class_name)
            for i = 1, #world.all_objects do
                local o = world.all_objects[i]
                if o.destroyed ~= true and world.game.Get_Object_Classification(o) == class_name then
                    set[#set + 1] = o
                end
            end
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
        Get_Companies_Occupying_Trench = function(trench, set)
            if type(trench) ~= 'table' or type(trench.occupants) ~= 'table' then
                return
            end
            if type(set) ~= 'table' then
                return
            end
            for i = 1, #trench.occupants do
                local occ = trench.occupants[i]
                if type(occ) == 'table' and occ.destroyed ~= true then
                    set[#set + 1] = occ
                end
            end
        end,
        Get_Trench_Occupied_By_Company = function(co)
            return type(co) == 'table' and co.trench or nil
        end,
        Register_Object_Signal = function(obj, sig, fn, ud)
            local h = { obj = obj, sig = sig, fn = fn, ud = ud, active = true }
            world.signals[#world.signals + 1] = h
            return h
        end,
        Unregister_Object_Signal = function(h)
            if type(h) == 'table' then
                h.active = false
            end
        end,
    }
    M.attach_timer_api(game)
    -- Build 17044257 tactical AI VM omits PGGame.Get_Object_By_ID unless explicitly opted in.
    if opts.enable_get_object_by_id then
        game.Get_Object_By_ID = function(id)
            return world.by_id[id]
        end
    end
    return game
end

local function build_tactical_pg_server(world, opts)
    return {
        Get_Current_Front_Battle_Count = function()
            return opts.battle_count or 1
        end,
        Can_See_Position = function(player, x, y)
            if type(opts.can_see) == 'function' then
                return opts.can_see(player, x, y)
            end
            return true
        end,
        Order_Company_With_Target_Position = function(co, action, x, y)
            world.orders.moves[#world.orders.moves + 1] = {
                id = co and co.id or nil,
                action = action,
                x = x,
                y = y,
            }
            return true
        end,
        Order_Company_With_Target_Object = function(co, action, tgt)
            world.orders.attacks[#world.orders.attacks + 1] = {
                id = co.id,
                action = action,
                tgt = tgt and tgt.id or nil,
            }
            return true
        end,
        Order_Company_Garrison_Trench = function(co, trench)
            world.orders.garrisons[#world.orders.garrisons + 1] = {
                id = co.id,
                trench = trench and trench.id or nil,
            }
            return true
        end,
        Order_Company_Ungarrison = function(co)
            world.orders.ungarrisons[#world.orders.ungarrisons + 1] = co.id
            return true
        end,
        Can_Ability_Target_Position = function()
            return true
        end,
        Use_Ability_Item_With_Target_Position = function(bat, ability, x, y, facing)
            world.orders.abilities[#world.orders.abilities + 1] = {
                bat = bat and bat.id or nil,
                ability = ability,
                x = x,
                y = y,
                facing = facing,
            }
            return true
        end,
        Console_Log = function(msg)
            world.logs[#world.logs + 1] = tostring(msg)
        end,
    }
end

---Create a build-17044257-faithful tactical AI world mock:
---  - no PGGame.Get_Object_By_ID by default (catches P222c)
---  - Is_Object_In_State returns nil when unset (catches P220d)
---  - Get_Company_Health returns 0..1 fraction (catches P220d/e)
---  - SpottedEnemyCompanies stays empty unless stock OffenseUpdate runs (catches P220d/P222c)
---  - run_stock_scout_check moves companies without damage (catches P220b/d/e)
---  - emit_soldier_deaths fires 6->0 per-soldier callbacks (catches P223b)
---@param opts table?
---@return table
function M.new_tactical_world(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local world = {
        ai_player = cfg.ai_player or 1,
        human_player = cfg.human_player or 2,
        supply = cfg.supply or 1000,
        attributes = cfg.attributes or {},
        ai_companies = {},
        owned_companies = {},
        manual_attack = {},
        trenches = {},
        enemies = {},
        all_objects = {},
        by_id = {},
        signals = {},
        orders = { moves = {}, attacks = {}, garrisons = {}, ungarrisons = {}, abilities = {} },
        logs = {},
    }
    world.game = build_tactical_pg_game(world, cfg)
    world.server = build_tactical_pg_server(world, cfg)
    world.data = {
        AIPlayer = world.ai_player,
        HumanPlayer = world.human_player,
        GamePhase = 'GAME_PHASE_TACTICAL_BATTLE',
        OffensiveMode = cfg.offensive == true,
        IsNotHistorical = true,
        MyHQTrench = cfg.hq,
        MyControlPoints = cfg.control_points or {},
        SpottedEnemyCompanies = {},
        SpottedEnemyEmplacements = {},
        AllMyArtillery = cfg.artillery or {},
        AttackTargets = { Targets = cfg.attack_targets or {}, HQTrench = cfg.enemy_hq },
        Assets = {
            DefensiveCompanies = make_asset_box(world.ai_companies),
            ManualAttackCompanies = make_asset_box(world.manual_attack),
            DefensiveTrenches = world.trenches,
        },
        OwnedForces = make_asset_box(world.owned_companies),
        EnemyForces = make_asset_box(world.enemies),
    }

    function world.add_object(obj, bucket)
        world.all_objects[#world.all_objects + 1] = obj
        world.by_id[obj.id] = obj
        if bucket == 'ai_company' then
            world.ai_companies[#world.ai_companies + 1] = obj
            world.owned_companies[#world.owned_companies + 1] = obj
        elseif bucket == 'trench' then
            world.trenches[#world.trenches + 1] = obj
        elseif bucket == 'enemy' then
            world.enemies[#world.enemies + 1] = obj
        end
        return obj
    end

    ---Simulate stock OffenseManager:ScoutCheck transferring `n` living companies out of DefensiveCompanies.
    function world.run_stock_scout_check(n)
        local moved = 0
        for _ = 1, (n or 1) do
            if #world.ai_companies > 0 then
                local co = table.remove(world.ai_companies)
                world.manual_attack[#world.manual_attack + 1] = co
                moved = moved + 1
            end
        end
        return moved
    end

    ---Emit build-17044257 ObjectHealthChanged callbacks to all active listeners for `obj`.
    function world.emit_health_changed(obj, old_hp, new_hp)
        local fired = 0
        for i = 1, #world.signals do
            local h = world.signals[i]
            if h.active and h.sig == 'ObjectHealthChanged' and h.obj == obj then
                h.fn({ Object = obj, OldHealth = old_hp, NewHealth = new_hp }, h.ud)
                fired = fired + 1
            end
        end
        return fired
    end

    ---Emit `count` per-soldier deaths (OldHealth=6 -> NewHealth=0, P223b).
    ---@return integer
    function world.emit_soldier_deaths(obj, count, soldier_hp)
        local hp = soldier_hp or 6.0
        local fired = 0
        for _ = 1, (count or 1) do
            fired = fired + world.emit_health_changed(obj, hp, 0.0)
        end
        return fired
    end

    ---Emit `count` ObjectHealthChanged callbacks with nil OldHealth/NewHealth (P222c).
    ---@return integer
    function world.emit_nil_hp_hits(obj, count)
        local fired = 0
        for _ = 1, (count or 1) do
            fired = fired + world.emit_health_changed(obj, nil, nil)
        end
        return fired
    end

    return world
end

---Return logged French Woods coordinates from P220e (InstanceLog_16000.txt):
---corner HQ, forward/rear firing trenches, approaching British Mark IV tanks at ~3300-4100u
---vs parked south-bank units at ~5800u.
---@return table
function M.french_woods_defense_setup()
    return {
        hq = { id = 1001, owner = 1, kind = 'TRENCH_HQ_GERMAN', x = 8600, y = 6200 },
        fwd_trench = { id = 1002, owner = 1, kind = 'FIRING_TRENCH_BASIC', x = 3860, y = 2820, facing = 90 },
        rear_trench = { id = 1003, owner = 1, kind = 'FIRING_TRENCH_BASIC', x = 6740, y = 4420, facing = 90 },
        south_tank = {
            id = 2001,
            owner = 2,
            kind = 'COMPANY_TANK_BRITISH_M4',
            x = 5311,
            y = -2774,
            hp = 1.0,
        },
        assault_tank = {
            id = 2002,
            owner = 2,
            kind = 'COMPANY_TANK_BRITISH_M4',
            x = 5377,
            y = 218,
            hp = 1.0,
        },
        assault_inf = {
            id = 2003,
            owner = 2,
            kind = 'COMPANY_INFANTRY_BRITISH_00',
            x = 5725,
            y = -216,
            hp = 1.0,
        },
    }
end

---Return a 150+ object Late-War French Woods enemy crowd stressing V2/Util.lua's 2048-node copy cap (P223c).
---@return table[]
function M.late_war_enemy_crowd()
    local enemies = {
        { id = 9001, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = -6000, y = -6000 },
    }
    for i = 1, 60 do
        enemies[#enemies + 1] = {
            id = 9100 + i,
            owner = 2,
            kind = 'TRENCH_CONNECTOR_ALLIED',
            x = -6000 + (i * 50),
            y = -5000,
        }
    end
    for i = 1, 60 do
        enemies[#enemies + 1] = {
            id = 9200 + i,
            owner = 2,
            kind = (i % 2 == 0) and 'FIRING_TRENCH_ALLIED' or 'TRENCH_SPUR_MG_ALLIED',
            x = -6000 + (i * 60),
            y = -5500,
        }
    end
    for i = 1, 30 do
        enemies[#enemies + 1] = {
            id = 9300 + i,
            owner = 2,
            kind = 'COMPANY_INF_BRITISH_00',
            x = -6000 + (i * 80),
            y = -5800,
        }
    end
    for i = 1, 100 do
        enemies[#enemies + 1] = {
            id = 9400 + i,
            owner = 2,
            kind = 'GRID_PLACE_RAZORWIRE_00',
            x = -5000 + (i * 40),
            y = -4800,
        }
    end
    return enemies
end

M.KV_MAX_ENTRIES = 320
M.KV_MAX_KEY_BYTES = 64
M.KV_MAX_VAL_BYTES = 16384
M.MAX_RECREATE_RULES = 640

local function valid_kv_key(key)
    return type(key) == 'string'
        and #key >= 1
        and #key <= M.KV_MAX_KEY_BYTES
        and key:match('^[A-Za-z0-9_.:%-]+$') ~= nil
end

local function make_kv_ops(state, max_entries, max_val_bytes)
    local kv = state.kv
    return {
        get = function(key)
            if not valid_kv_key(key) then
                return nil, 'ERR_ARG_VALUE: arg #1 (key) must match [A-Za-z0-9_.:-]{1,64}'
            end
            return kv[key], nil
        end,
        set = function(key, val)
            if not valid_kv_key(key) then
                state.rejected_kv = state.rejected_kv + 1
                return nil, 'ERR_ARG_VALUE: arg #1 (key) must match [A-Za-z0-9_.:-]{1,64}'
            end
            if type(val) ~= 'string' or #val > max_val_bytes then
                state.rejected_kv = state.rejected_kv + 1
                return nil, 'ERR_ARG_VALUE: arg #2 (value) must be string <= 16384 bytes'
            end
            if kv[key] == nil then
                if state.kv_count >= max_entries then
                    state.rejected_kv = state.rejected_kv + 1
                    return nil, 'ERR_KV_REJECTED: invalid key or store full'
                end
                state.kv_count = state.kv_count + 1
                if state.kv_count > state.peak_kv then
                    state.peak_kv = state.kv_count
                end
            end
            kv[key] = val
            return true, nil
        end,
        del = function(key)
            if not valid_kv_key(key) then
                state.rejected_kv = state.rejected_kv + 1
                return nil, 'ERR_ARG_VALUE: arg #1 (key) must match [A-Za-z0-9_.:-]{1,64}'
            end
            local existed = kv[key] ~= nil
            if existed then
                kv[key] = nil
                state.kv_count = state.kv_count - 1
            end
            return existed, nil
        end,
    }
end

---Create a C++-faithful offline KV + recreate-rule bridge double matching
---`engine/step.hpp` (`320` KV entries, `64` B key `[A-Za-z0-9_.:-]`, `16384` B value,
---`640` recreate rules) and `engine/bridge.cpp` error codes.
---@param opts table?
---@return table
function M.make_bridge(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local max_entries = cfg.max_entries or M.KV_MAX_ENTRIES
    local max_val_bytes = cfg.max_val_bytes or M.KV_MAX_VAL_BYTES
    local max_rules = cfg.max_rules or M.MAX_RECREATE_RULES
    local vm_id = cfg.vm_id or 1
    local state = {
        kv = {},
        rules = {},
        rule_set = {},
        kv_count = 0,
        peak_kv = 0,
        peak_rules = 0,
        rejected_kv = 0,
        rejected_rules = 0,
        returned = false,
    }
    local ops = make_kv_ops(state, max_entries, max_val_bytes)
    local api = {
        Log = function()
            return true, nil
        end,
        Get_Info = function()
            return { vm_id = vm_id }, nil
        end,
        Is_Tactical_Return = function()
            return state.returned, nil
        end,
        Consume_Tactical_Return = function()
            local was = state.returned
            state.returned = false
            return was, nil
        end,
        KV_Get = ops.get,
        KV_Set = ops.set,
        KV_Del = ops.del,
        clear = function()
            state.rules, state.rule_set = {}, {}
            return true, nil
        end,
        rule = function(region, depth, side, leaf)
            if side ~= 'ALLIED' and side ~= 'GERMAN' then
                state.rejected_rules = state.rejected_rules + 1
                return nil, 'ERR_ARG_VALUE'
            end
            local k = tostring(region) .. ':' .. tostring(depth) .. ':' .. side .. ':' .. tostring(leaf or '*')
            if state.rule_set[k] then
                state.rejected_rules = state.rejected_rules + 1
                return nil, 'ERR_DUPLICATE: duplicate recreate rule'
            end
            if #state.rules >= max_rules then
                state.rejected_rules = state.rejected_rules + 1
                return nil, 'ERR_RULES_FULL: recreate rule table full'
            end
            state.rule_set[k] = true
            state.rules[#state.rules + 1] = { region = region, depth = depth, side = side, leaf = leaf }
            if #state.rules > state.peak_rules then
                state.peak_rules = #state.rules
            end
            return true, nil
        end,
    }
    if cfg.region_reader then
        api.region_state = cfg.region_reader
    end
    return {
        api = api,
        kv = state.kv,
        set_returned = function(flag)
            state.returned = flag == true
        end,
        stats = function()
            return {
                kv = state.kv_count,
                peak_kv = state.peak_kv,
                rules = #state.rules,
                peak_rules = state.peak_rules,
                rejected_kv = state.rejected_kv,
                rejected_rules = state.rejected_rules,
            }
        end,
    }
end

return M
