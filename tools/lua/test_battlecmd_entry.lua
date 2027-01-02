-- Offline live-signature integration test for `AI.Commander.V2_BattleCmd_Entry`.
-- Exercises the exact build-17044257 ServerAI VM contract inside an isolated `setfenv` sandbox:
--   * No `PGGame.Get_Object_By_ID` (cached live handle resolution)
--   * `PGGame.Get_Trench_Occupation(tr, player_ref)` requires player handle (not integer ID)
--   * `PreBattleManager:Init(_gd)` + `PreBattleManager:PurchaseTrenches(player, supply, layout)`
--     end-to-end through Takeover -> Shell -> Entry -> SpawnAsset (no `_00` above tier 1)
--   * `DefenseManager:AllocateDefenses` buys paid pre-battle infantry and garrisons them
--   * `MoveToLocation` + `Order_Company_Ungarrison`, artillery fire, no false 480s clock-hold
--   * Mid-battle Save/Load hydration via `V2_BattleCmd_State`
--   * Pre-battle rollback to stock `PurchaseTrenches` + gating of phase/purchase hooks

package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local ENTRY_PATH = 'mod/Data/luaversions/current/lua/AI/Commander/V2_BattleCmd_Entry.lua'

local function confirm(cond, msg)
    if not cond then
        error('FAIL: ' .. tostring(msg), 2)
    end
end

local function load_entry(env)
    local chunk = assert(loadfile(ENTRY_PATH))
    setfenv(chunk, env)
    chunk()
end

local function build_base_env(ai_player, human_player, objs, log)
    local next_id = 500
    local function register_obj(o)
        objs[#objs + 1] = o
        return o
    end

    ---@type table<string, any>
    local env = {
        math = math,
        string = string,
        table = table,
        pairs = pairs,
        ipairs = ipairs,
        next = next,
        pcall = pcall,
        xpcall = xpcall,
        error = error,
        type = type,
        tonumber = tonumber,
        tostring = tostring,
        select = select,
        unpack = unpack,
        require = function(name)
            if name == 'AI.TGWAI' then
                return true
            end
            return require(name)
        end,
        PGAI = {
            Get_Local_Player = function()
                return ai_player
            end,
        },
        PGGame = {
            Create_ObjectSet = function()
                return {}
            end,
            Collect_Player_Objects = function(set, player)
                for i = 1, #objs do
                    if objs[i].owner == player then
                        set[#set + 1] = objs[i]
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
            Is_Object_Valid = function(ref)
                return type(ref) == 'table' and ref.id ~= nil
            end,
            Is_Object_In_State = function(ref, st)
                return type(ref) == 'table' and type(ref.states) == 'table' and ref.states[st] == true
            end,
            Get_Object_ID = function(ref)
                return type(ref) == 'table' and ref.id or nil
            end,
            Get_Object_Owner_Player = function(ref)
                return type(ref) == 'table' and ref.owner or nil
            end,
            Is_Object_State_String_Valid = function(st)
                return type(st) == 'string' and st ~= ''
            end,
            -- Intentionally omit `Get_Object_By_ID` to mirror build-17044257 ServerAI VM.
            Get_Object_Classification = function(ref)
                return ref.cls
            end,
            Get_Object_Type_Name = function(ref)
                return ref.ot
            end,
            Get_Object_X = function(ref)
                return ref.x or 0
            end,
            Get_Object_Y = function(ref)
                return ref.y or 0
            end,
            Get_Object_Facing = function(ref)
                return ref.facing or 90
            end,
            Get_Capture_Point_Owning_Team = function(ref)
                return ref.team or 2
            end,
            Get_Company_Health = function(ref)
                return ref.hp or 100
            end,
            Get_Trench_Occupied_By_Company = function(ref)
                return ref.occ_tr
            end,
            Get_Trench_Max_Occupation = function(ref)
                return ref.max_occ or 2
            end,
            Get_Trench_Occupation = function(tr, player_ref)
                confirm(player_ref == ai_player, 'Get_Trench_Occupation requires player handle, not integer ID')
                return tr.occ or 0
            end,
            Get_First_Player_Of_Faction = function(fac)
                return fac == 2 and ai_player or human_player
            end,
            Get_Player_Currency = function(p)
                return p.currency or 0
            end,
            Get_Player_Population = function()
                return 4
            end,
            Get_Player_Faction = function(p)
                return p.faction
            end,
            Get_Object_Attribute_Value = function(p, attr)
                if type(p) == 'table' and type(p.attrs) == 'table' and p.attrs[attr] ~= nil then
                    return p.attrs[attr]
                end
                if attr == 'InfantryCompanyGermanCount' then
                    return 8
                end
                return 0
            end,
            Get_Is_Campaign = function()
                return false
            end,
            Get_Nearest_Passable_Point = function(_, _, x, y)
                return true, x + 5, y + 5
            end,
            Create_Timer = function()
                local t = { id = #log.timers + 1 }
                log.timers[#log.timers + 1] = t
                return t
            end,
            Start_Timer = function(handle, rep, sec, fn)
                handle.running = true
                handle.rep = rep
                handle.sec = sec
                handle.fn = fn
            end,
            Register_Global_Signal = function(sig, fn)
                log.signals[sig] = fn
            end,
            Register_Object_Signal = function(ref, sig, fn, ud)
                log.obj_signals[#log.obj_signals + 1] = { ref = ref, sig = sig, fn = fn, ud = ud }
                return true
            end,
        },
        PGServer = {
            Can_See_Position = function()
                return true
            end,
            Order_Company_Garrison_Trench = function(comp, tr)
                comp.occ_tr = tr
                log.garrison_orders[#log.garrison_orders + 1] = { cid = comp.id, tid = tr.id }
                return true
            end,
            Order_Company_Ungarrison = function(comp)
                comp.occ_tr = nil
                log.ungarrison_orders[#log.ungarrison_orders + 1] = comp.id
                return true
            end,
            Order_Company_With_Target_Position = function(comp, ord, x, y)
                confirm(ord == 'MoveToLocation', 'expected MoveToLocation, got ' .. tostring(ord))
                log.move_orders[#log.move_orders + 1] = { cid = comp.id, ord = ord, x = x, y = y }
                return true
            end,
            Can_Ability_Target_Position = function()
                return true
            end,
            Use_Ability_Item_With_Target_Position = function(ref, ability, x, y)
                log.fire_orders[#log.fire_orders + 1] = { id = ref.id, ability = ability, x = x, y = y }
                return true
            end,
            Use_Ability_Item_With_No_Target = function(ref, ability)
                log.balloon_toggles[#log.balloon_toggles + 1] = { id = ref.id, ability = ability }
                ref.states = ref.states or {}
                ref.states.IsDeployed = ref.states.IsDeployed ~= true
                return true
            end,
            Queue_Pre_Battle_Artillery_Event = function(_, days)
                log.prebattle_bombardments[#log.prebattle_bombardments + 1] = days
                return true
            end,
            Create_Reinforcement = function(player, obj_type, x, y, _, fail_reason)
                if (player.currency or 0) < 50 then
                    if type(fail_reason) == 'table' then
                        fail_reason[0] = 'DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY'
                    end
                    return nil
                end
                player.currency = player.currency - 50
                next_id = next_id + 1
                local co = register_obj({
                    id = next_id,
                    owner = player,
                    cls = 'Company',
                    ot = obj_type,
                    x = x,
                    y = y,
                    states = {},
                    hp = 100,
                })
                log.reinforcements[#log.reinforcements + 1] = { id = co.id, ot = obj_type, x = x, y = y }
                return co
            end,
        },
        Companies = {
            NewList = function(_, name)
                return { name = name }
            end,
        },
        PreBattleManager = {
            Init = function(self, gd)
                self.GameplayData = gd
            end,
            PurchaseTrenches = function()
                log.stock_pbm_purchase = log.stock_pbm_purchase + 1
                return 99
            end,
            Supplement = function()
                return 100
            end,
            GetBaseObjectType = function(_, row)
                if row.ObjectType == 'CROSS_FACTION_TRENCH_00' then
                    row.ObjectType = 'FIRING_TRENCH_BASIC_00'
                end
                return row
            end,
            SpawnAsset = function(_, player, row)
                confirm(player == ai_player, 'SpawnAsset must receive live player handle')
                local price = string.find(row.ObjectType, 'SPUR', 1, true) and 30 or 20
                player.currency = math.max(0, player.currency - price)
                next_id = next_id + 1
                local tr = register_obj({
                    id = next_id,
                    owner = player,
                    cls = 'Building',
                    ot = row.ObjectType,
                    x = row.Position.X,
                    y = row.Position.Y,
                    facing = row.Facing,
                    states = {},
                    max_occ = 2,
                    occ = 0,
                })
                log.spawned_assets[#log.spawned_assets + 1] = row.ObjectType
                return tr, nil, 0
            end,
        },
        DefenseManager = {
            Init = function(self, _, gd)
                self.GameplayData = gd
                self.Assets = {}
                self.UpdateTimer = {
                    stopped = false,
                    Stop = function(t)
                        t.stopped = true
                    end,
                }
            end,
            AllocateDefenses = function() end,
            SpawnDefenders = function()
                return {}
            end,
            SendDefenders = function() end,
            AllocateTrenches = function() end,
            AdjustDefenses = function() end,
        },
        OffenseManager = {
            Init = function(self, _, gd)
                self.GameplayData = gd
                self.UpdateTimer = {
                    stopped = false,
                    Stop = function(t)
                        t.stopped = true
                    end,
                }
            end,
            CoordinateAttackers = function() end,
            Director = function() end,
            Director_CheckCeaseFireOrSurrender = function() end,
            ScoutCheck = function() end,
            Rally = function() end,
            IsRallyComplete = function() end,
            AttackWithRalliedForces = function() end,
            Attack = function() end,
            SendAttackForce = function() end,
            ManualAttack = function() end,
            RallyUnits = function() end,
            ReturnToDefense = function() end,
            ContinueAttacking = function() end,
            ConductUndermining = function() end,
            RedirectRally = function() end,
            ReturnAttackers = function() end,
        },
        AbilityManager = {
            RequestArtillery = function() end,
            FireArtillery = function() end,
            LaunchAirMission = function() end,
            AdjustBalloons = function() end,
        },
        EventManager = {
            Init = function() end,
            EventFunctions = {
                FireActions = function() end,
                FireAction = function() end,
                FireActionDelayed = function() end,
                FireActionRepeat = function() end,
                FireActionsWithDelay = function() end,
            },
        },
        TrenchManager = { EnterTrench = function() end },
        CompanyBehaviors = {},
        InitializeAI = function() end,
    }
    return env
end

local function make_env()
    local ai_player = {
        id = 2,
        kind = 'Player',
        faction = 'Faction2',
        currency = 850,
        states = { TECH_TWAR_TrenchEngineer_1 = true },
    }
    local human_player = { id = 1, kind = 'Player', faction = 'Faction1', currency = 650, states = {} }
    local objs = {
        {
            id = 10,
            owner = ai_player,
            cls = 'Building',
            ot = 'GERMAN_COMMAND_TRENCH',
            x = 0,
            y = -8000,
            states = { HQ = true },
            max_occ = 2,
            occ = 0,
        },
        {
            id = 11,
            owner = ai_player,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = 0,
            y = -3000,
            states = {},
            max_occ = 2,
            occ = 0,
        },
        {
            id = 12,
            owner = ai_player,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = 0,
            y = -6500,
            states = {},
            max_occ = 2,
            occ = 0,
        },
        {
            id = 20,
            owner = ai_player,
            cls = 'CapturePoint',
            ot = 'CP_A',
            x = 0,
            y = -2800,
            states = { CapturePoint = true },
            team = 2,
        },
        {
            id = 30,
            owner = ai_player,
            cls = 'Company',
            ot = 'COMPANY_ARTY_GERMAN_HOWITZER_00',
            x = 0,
            y = -7800,
            states = { AR_TYPE_ARTILLERY_HEAVY = true },
            hp = 100,
        },
        {
            id = 31,
            owner = ai_player,
            cls = 'Company',
            ot = 'COMPANY_ARTY_FRENCH_75',
            x = 120,
            y = -7800,
            states = { AR_TYPE_ARTILLERY_LIGHT = true },
            hp = 100,
        },
        {
            id = 32,
            owner = ai_player,
            cls = 'Company',
            ot = 'BOMBER_GERMAN_GOTHA',
            x = 200,
            y = -4000,
            states = { ScoreTrackAircraft = true },
            hp = 100,
        },
        {
            id = 90,
            owner = human_player,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_BRITISH',
            x = 200,
            y = -1200,
            states = { AR_TYPE_INFANTRY = true },
            hp = 100,
        },
        {
            id = 91,
            owner = human_player,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_BRITISH',
            x = 240,
            y = -1220,
            states = { AR_TYPE_INFANTRY = true },
            hp = 100,
        },
        {
            id = 92,
            owner = human_player,
            cls = 'Company',
            ot = 'COMPANY_ARTY_BRITISH_BL60',
            x = 0,
            y = -2600,
            states = {},
            hp = 100,
        },
        {
            id = 93,
            owner = human_player,
            cls = 'Company',
            ot = 'RECON_BIPLANE_BRITISH',
            x = 0,
            y = -2800,
            states = {},
            hp = 100,
        },
    }
    local log = {
        spawned_assets = {},
        reinforcements = {},
        garrison_orders = {},
        move_orders = {},
        ungarrison_orders = {},
        fire_orders = {},
        balloon_toggles = {},
        prebattle_bombardments = {},
        stock_pbm_purchase = 0,
        signals = {},
        obj_signals = {},
        timers = {},
    }
    local env = build_base_env(ai_player, human_player, objs, log)
    return env, ai_player, human_player, log, objs
end

local function verify_saveload_hydration(saved_state)
    local reload_env, reload_ai, reload_hum, reload_log = make_env()
    reload_env.V2_BattleCmd_State = saved_state
    reload_env.AIData = { AIPlayer = reload_ai, HumanPlayer = reload_hum, IsNotHistorical = true }
    load_entry(reload_env)
    reload_env.V2_BC_Tick()
    confirm(reload_env.V2_BattleCmd_State.elapsed == 2.0, 'reloaded entry hydrates state and resumes ticking')
    confirm(
        reload_env.V2_BattleCmd_State.own_flag_ids[1] == 20 and reload_env.V2_BattleCmd_State.own_team == 2,
        'reloaded entry preserves initial flag IDs and own_team'
    )
    confirm(
        type(reload_env.V2_BattleCmd_State.cmd.support) == 'table'
            and reload_env.V2_BattleCmd_State.cmd.support.leases[31] ~= nil,
        'committed FireSupport gun lease persists across mid-battle Save/Load'
    )
    confirm(
        #reload_log.obj_signals == 0 and reload_env.V2_BattleCmd_State.watched_enemy_arty_ids[1] == 92,
        'Save/Load restores watched_enemy_arty_ids without duplicate Register_Object_Signal'
    )
end

local function test_live_prebattle_deploy_tick_and_saveload()
    local env, ai_player, human_player, log = make_env()
    load_entry(env)
    env.InitializeAI(ai_player)
    confirm(
        type(env.V2_BattleCmd_State) == 'table' and env.V2_BattleCmd_State.enabled == true,
        'state exported'
    )

    local live_gd = {
        AIPlayer = ai_player,
        HumanPlayer = human_player,
        OffensiveMode = false,
        IsNotHistorical = true,
        Currency_CampaignMinimumSupplement = 250,
    }
    env.PreBattleManager:Init(live_gd)
    confirm(live_gd.Currency_CampaignMinimumSupplement == 0, 'pbm:Init zeroes live _gd supplements')

    local layout = {
        { ObjectType = 'CROSS_FACTION_TRENCH_00', Position = { X = -400, Y = -6200 }, Facing = 90 },
        { ObjectType = 'FIRING_TRENCH_BASIC_01', Position = { X = 400, Y = -3200 }, Facing = 90 },
        { ObjectType = 'TRENCH_SPUR_MG_00', Position = { X = 200, Y = -3000 }, Facing = 270 },
    }
    local spent = env.PreBattleManager:PurchaseTrenches(ai_player, 480, layout)
    confirm(type(spent) == 'number' and spent > 0, 'PurchaseTrenches spends via SpawnAsset')
    confirm(log.stock_pbm_purchase == 0, 'stock PurchaseTrenches suppressed')
    local saw_l2_clean = false
    for i = 1, #log.spawned_assets do
        confirm(
            not string.find(log.spawned_assets[i], 'TRENCH_TRIANGLE_TEST_00', 1, true),
            'L2 upgrade must omit _00 suffix'
        )
        if log.spawned_assets[i] == 'TRENCH_TRIANGLE_TEST' then
            saw_l2_clean = true
        end
    end
    confirm(saw_l2_clean, 'L2 rear-junction upgrade spawns TRENCH_TRIANGLE_TEST without _00')

    env.DefenseManager:Init(ai_player, live_gd)
    env.OffenseManager:Init(ai_player, live_gd)
    confirm(env.DefenseManager.UpdateTimer.stopped and env.OffenseManager.UpdateTimer.stopped, 'timers stopped')

    env.DefenseManager:AllocateDefenses({})
    confirm(#log.reinforcements >= 4, 'AllocateDefenses purchases paid pre-battle infantry')
    confirm(#log.garrison_orders >= 4, 'purchased infantry receive garrison orders without Get_Object_By_ID')
    for i = 1, #log.garrison_orders do
        local cid = log.garrison_orders[i].cid
        confirm(
            cid ~= 30 and cid ~= 31 and cid ~= 32,
            'own COMPANY_ARTY_* and mission aircraft never receive trench garrison orders'
        )
    end

    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(#log.timers == 1 and type(log.timers[1].fn) == 'function', 'battle tick timer started')
    log.timers[1].fn()
    confirm(#log.fire_orders >= 1, 'real stock COMPANY_ARTY_* battery fires on visible enemy')
    confirm(
        log.fire_orders[1].id == 31 and log.fire_orders[1].x >= 200,
        'light COMPANY_ARTY_FRENCH_75 targets infantry, skipping enemy COMPANY_ARTY_* and recon biplane'
    )
    confirm(
        env.V2_BattleCmd_State.cmd ~= nil and env.V2_BattleCmd_State.elapsed == 1.0,
        'cmd + elapsed persisted'
    )
    confirm(
        type(env.V2_BattleCmd_State.own_flag_ids) == 'table' and env.V2_BattleCmd_State.own_flag_ids[1] == 20,
        'initial own flag IDs persisted for SaveLoad'
    )

    -- Mid-battle Save/Load hydration: reload fresh chunk carrying only persisted V2_BattleCmd_State
    confirm(#log.obj_signals == 1 and log.obj_signals[1].ref.id == 92, 'watches enemy arty once before save')
    verify_saveload_hydration(env.V2_BattleCmd_State)
end

local function test_live_fire_support_balloon_tank_and_prebattle()
    local env, ai_player, human_player, log, objs = make_env()
    ai_player.currency = 1300
    ai_player.states.TECH_MECH_AdvArtillery_1 = true
    ai_player.attrs = { ArtilleryCompanySiegeCount = 1, InfantryCompanyGermanCount = 8 }
    -- Add own balloon (+ proxy), brush-concealed enemy, 4 visible enemy works, and enemy tank
    objs[#objs + 1] = {
        id = 40,
        owner = ai_player,
        cls = 'Building',
        ot = 'OBSERVATION_BALLOON_GERMAN',
        x = 0,
        y = -5000,
        states = { IsDeployed = true },
    }
    objs[#objs + 1] = {
        id = 41,
        owner = ai_player,
        cls = 'Building',
        ot = 'OBSERVATION_BALLOON_GERMAN_PROXY',
        x = 20,
        y = -5000,
        states = {},
    }
    objs[#objs + 1] = {
        id = 94,
        owner = human_player,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH',
        x = -3500,
        y = -1200,
        states = { AR_TYPE_INFANTRY = true, IsInBrush = true },
        hp = 100,
    }
    objs[#objs + 1] = {
        id = 95,
        owner = human_player,
        cls = 'Company',
        ot = 'COMPANY_TANK_BRITISH_M4',
        x = -1800,
        y = -1000,
        states = { AR_TYPE_TANK_HEAVY = true },
        hp = 100,
    }
    for k = 1, 4 do
        objs[#objs + 1] = {
            id = 200 + k,
            owner = human_player,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = -1500 + k * 600,
            y = 1200,
            states = {},
        }
    end
    load_entry(env)
    env.InitializeAI(ai_player)
    local atk_gd = {
        AIPlayer = ai_player,
        HumanPlayer = human_player,
        OffensiveMode = true,
        IsNotHistorical = true,
        GamePhase = 'GAME_PHASE_PRE_BATTLE',
        Currency_CampaignMinimumSupplement = 250,
    }
    env.PreBattleManager:Init(atk_gd)
    env.PreBattleManager:PurchaseTrenches(ai_player, 1300, {})
    confirm(
        #log.prebattle_bombardments == 1 and log.prebattle_bombardments[1] == 2,
        'queues surplus prebattle bombardment'
    )

    -- Flip to tactical battle on defense and trigger enemy balloon buster spawn via ServerObjectCreationEvent!
    atk_gd.OffensiveMode = false
    atk_gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    env.DefenseManager:Init(ai_player, atk_gd)
    env.OffenseManager:Init(ai_player, atk_gd)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(type(log.signals.ServerObjectCreationEvent) == 'function', 'registers ServerObjectCreationEvent')
    log.signals.ServerObjectCreationEvent({
        ObjectID = 900,
        Object = {
            id = 900,
            owner = human_player,
            cls = 'Company',
            ot = 'COMPANY_AIRCRAFT_BRITISH_BALLOON_BUSTING',
            x = 0,
            y = -2000,
            states = { AR_TYPE_AIRCRAFT = true },
        },
    })
    log.timers[1].fn()
    confirm(
        #log.balloon_toggles == 1 and log.balloon_toggles[1].id == 40,
        'retracts real balloon (not proxy) on buster'
    )
    local lease30 = env.V2_BattleCmd_State.cmd.support.leases[30]
    confirm(lease30 ~= nil and lease30.kind == 'anti_tank', 'heavy gun 30 engages tank via TankCoord anti_tank')
    for i = 1, #log.fire_orders do
        confirm(log.fire_orders[i].x > -3000, 'brush-concealed enemy 94 at x=-3500 never targeted')
    end
end

local function test_live_acoustic_cb_light_no_tank_and_attack_tank()
    -- 1. Light-only battery must NOT waste suppression shells on a tank; acoustic CB needs 2 shots in fog.
    local env, ai_player, human_player, log, objs = make_env()
    for i = #objs, 1, -1 do
        local oid = objs[i].id
        if oid == 30 or oid == 90 or oid == 91 or oid == 92 then
            table.remove(objs, i)
        end
    end
    objs[#objs + 1] = {
        id = 95,
        owner = human_player,
        cls = 'Company',
        ot = 'COMPANY_TANK_BRITISH_M4',
        x = -1800,
        y = -1000,
        states = { AR_TYPE_TANK_HEAVY = true },
        hp = 100,
    }
    objs[#objs + 1] = {
        id = 96,
        owner = human_player,
        cls = 'Company',
        ot = 'COMPANY_ARTY_BRITISH_BL60',
        x = 500,
        y = 4500,
        states = { AR_TYPE_ARTILLERY_HEAVY = true },
        hp = 100,
    }
    env.PGServer.Can_See_Position = function(_, _, y)
        return y < 3000
    end
    load_entry(env)
    env.InitializeAI(ai_player)
    local gd =
        { AIPlayer = ai_player, HumanPlayer = human_player, OffensiveMode = false, IsNotHistorical = true }
    env.DefenseManager:Init(ai_player, gd)
    env.OffenseManager:Init(ai_player, gd)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    log.timers[1].fn()
    confirm(#log.fire_orders == 0, 'light gun 31 does not waste suppression on enemy tank 95')
    confirm(#log.obj_signals == 1 and log.obj_signals[1].ref.id == 96, 'watches hidden enemy arty 96')

    -- Add heavy gun 30 and fire 1 acoustic shot (ignored), then 2nd shot (confirmed CB fires!).
    objs[#objs + 1] = {
        id = 30,
        owner = ai_player,
        cls = 'Company',
        ot = 'COMPANY_ARTY_GERMAN_HOWITZER_00',
        x = 0,
        y = -7800,
        states = { AR_TYPE_ARTILLERY_HEAVY = true },
        hp = 100,
    }
    env.V2_BC_OnEnemyArtyFired(nil, { gun_id = 96 })
    log.timers[1].fn()
    confirm(
        env.V2_BattleCmd_State.cmd.support.leases[30].kind == 'anti_tank',
        '1 acoustic ping stays unconfirmed'
    )
    -- Remove tank and advance past heavy cooldown, then emit 2nd acoustic ping -> fires confirmed CB!
    for i = #objs, 1, -1 do
        if objs[i].id == 95 then
            table.remove(objs, i)
        end
    end
    for _ = 1, 82 do
        log.timers[1].fn()
    end
    ai_player.currency = 600
    local before_cb = #log.fire_orders
    env.V2_BC_OnEnemyArtyFired(nil, { gun_id = 96 })
    log.timers[1].fn()
    confirm(
        #log.fire_orders == before_cb + 1 and log.fire_orders[#log.fire_orders].y == 4500,
        '2nd ping fires CB'
    )
end

local function test_live_attack_tank_moves_to_enemy_flag()
    -- Attack-role step_live_attack_tanks advances own tank toward ENEMY flag (y=4000), not own flag (y=-2800).
    local aenv, a_ai, a_hum, alog, aobjs = make_env()
    aobjs[#aobjs + 1] = {
        id = 21,
        owner = a_hum,
        cls = 'CapturePoint',
        ot = 'CP_B',
        x = 0,
        y = 4000,
        states = { CapturePoint = true },
        team = 1,
    }
    aobjs[#aobjs + 1] = {
        id = 60,
        owner = a_ai,
        cls = 'Company',
        ot = 'COMPANY_TANK_GERMAN_M4',
        x = 0,
        y = -1500,
        states = { AR_TYPE_TANK_HEAVY = true },
        hp = 100,
    }
    aobjs[#aobjs + 1] = {
        id = 61,
        owner = a_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -1600,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    load_entry(aenv)
    aenv.InitializeAI(a_ai)
    local agd = { AIPlayer = a_ai, HumanPlayer = a_hum, OffensiveMode = true, IsNotHistorical = true }
    aenv.DefenseManager:Init(a_ai, agd)
    aenv.OffenseManager:Init(a_ai, agd)
    alog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    alog.timers[1].fn()
    local moved_to_enemy = false
    for i = 1, #alog.move_orders do
        if alog.move_orders[i].cid == 60 and alog.move_orders[i].y >= 3900 then
            moved_to_enemy = true
        end
    end
    confirm(moved_to_enemy, 'attacking tank moves toward enemy flag (y=4000), not own flag')
end

local function test_prebattle_rollback_and_gating()
    local env, ai_player, _, log = make_env()
    load_entry(env)
    env.InitializeAI(ai_player)
    env.DefenseManager:Init(ai_player, { AIPlayer = ai_player, IsNotHistorical = true })
    env.OffenseManager:Init(ai_player, { AIPlayer = ai_player, IsNotHistorical = true })
    env.PreBattleManager.SpawnAsset = nil
    local ret = env.PreBattleManager:PurchaseTrenches(ai_player, 200, {})
    confirm(ret == 99 and log.stock_pbm_purchase == 1, 'error rolls back to stock PurchaseTrenches')
    confirm(env.V2_BattleCmd_State.rolled_back == true, 'state records rollback')

    local before_orders = #log.garrison_orders
    local before_reinf = #log.reinforcements
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    env.V2_BestAI_PurchaseTrenches(env.PreBattleManager, ai_player, 200, {})
    confirm(
        #log.garrison_orders == before_orders and #log.reinforcements == before_reinf,
        'rolled-back entry stays gated'
    )
end

local function test_historical_tutorial_exclusion_and_delayed_attack_role()
    -- 1. Delayed Historical Battle Init(gd) restores prior AIData + hooks, leaves hist_gd untouched
    local env, ai_player, human_player, log = make_env()
    local prior_gd = { IsNotHistorical = true, Currency_CampaignMinimumSupplement = 100 }
    env.AIData = prior_gd
    load_entry(env)
    env.InitializeAI(ai_player)
    confirm(prior_gd.Currency_CampaignMinimumSupplement == 0, 'initial AIData zeroed on bind')
    local hist_gd = {
        AIPlayer = ai_player,
        HumanPlayer = human_player,
        OffensiveMode = false,
        IsNotHistorical = false,
        Currency_CampaignMinimumSupplement = 250,
    }
    env.PreBattleManager:Init(hist_gd)
    confirm(prior_gd.Currency_CampaignMinimumSupplement == 100, 'prior AIData restored before rebind')
    confirm(hist_gd.Currency_CampaignMinimumSupplement == 250, 'historical battle supplements stay intact')
    confirm(env.V2_BattleCmd_State.is_normal_battle == false, 'state marks historical battle excluded')
    local ret = env.PreBattleManager:PurchaseTrenches(ai_player, 200, {})
    confirm(ret == 99 and log.stock_pbm_purchase == 1, 'historical battle runs stock PurchaseTrenches')
    env.DefenseManager:Init(ai_player, hist_gd)
    env.OffenseManager:Init(ai_player, hist_gd)
    confirm(
        not env.DefenseManager.UpdateTimer.stopped and not env.OffenseManager.UpdateTimer.stopped,
        'historical battle leaves stock timers running'
    )

    -- 2. Delayed Tutorial Init(gd) also excludes takeover cleanly
    local tenv, t_ai, t_hum, tlog = make_env()
    load_entry(tenv)
    tenv.InitializeAI(t_ai)
    local tut_gd = {
        AIPlayer = t_ai,
        HumanPlayer = t_hum,
        IsNotHistorical = true,
        TutorialActive = true,
        Currency_CampaignMinimumSupplement = 175,
    }
    tenv.PreBattleManager:Init(tut_gd)
    confirm(tut_gd.Currency_CampaignMinimumSupplement == 175, 'tutorial supplements stay intact')
    confirm(tenv.V2_BattleCmd_State.is_normal_battle == false, 'state marks tutorial excluded')
    confirm(
        tenv.PreBattleManager:PurchaseTrenches(t_ai, 200, {}) == 99 and tlog.stock_pbm_purchase == 1,
        'tutorial stock'
    )

    -- 3. Delayed OffensiveMode = true reconciles role to 'attack' and skips defender prebattle infantry
    local aenv, a_ai, a_hum, alog = make_env()
    load_entry(aenv)
    aenv.InitializeAI(a_ai)
    local atk_gd = {
        AIPlayer = a_ai,
        HumanPlayer = a_hum,
        OffensiveMode = true,
        IsNotHistorical = true,
        Currency_CampaignMinimumSupplement = 250,
    }
    aenv.PreBattleManager:Init(atk_gd)
    aenv.DefenseManager:Init(a_ai, atk_gd)
    aenv.OffenseManager:Init(a_ai, atk_gd)
    aenv.DefenseManager:AllocateDefenses({})
    confirm(aenv.V2_BattleCmd_State.cmd.role == 'attack', 'delayed OffensiveMode flips role to attack')
    confirm(#alog.reinforcements == 0, 'attack role skips defender prebattle infantry purchase')
end

local function test_p313d_entry_fog_saveload_dead_mirror_and_noncaching_require()
    -- 1. P313d North 2-trench prebattle purchase + F16 Razorwire, SOUTH mortar conversion & rollback
    local env, ai_p, hum_p, log, objs = make_env()
    objs[1].x, objs[1].y = -940, 10820
    objs[4].x, objs[4].y = -7180, 5900
    objs[#objs + 1] = {
        id = 22,
        owner = ai_p,
        cls = 'CapturePoint',
        ot = 'CP_Y',
        x = 7660,
        y = 5660,
        states = { CapturePoint = true },
        team = 2,
    }
    ai_p.currency = 12000
    ai_p.states.TECH_TWAR_FieldDeter_1 = true
    ai_p.states.TECH_TWAR_FieldDeter_3 = true
    ai_p.states.TECH_TWAR_IndirectWeapon_1 = true
    env.PGGame.Get_Player_Team_ID = function(p)
        return p == ai_p and 2 or 1
    end
    load_entry(env)
    env.InitializeAI(ai_p)
    local gd = { AIPlayer = ai_p, HumanPlayer = hum_p, OffensiveMode = false, IsNotHistorical = true }
    env.PreBattleManager:Init(gd)
    local p313_layout = {
        { ObjectType = 'FIRING_TRENCH_BASIC', Position = { X = -7180, Y = 3620 }, Facing = 269.978 },
        { ObjectType = 'FIRING_TRENCH_BASIC', Position = { X = 7220, Y = 3620 }, Facing = 269.978 },
        { ObjectType = 'TRENCH_SPUR_MG_GERMAN_01', Position = { X = -6900, Y = 3800 }, Facing = 90 },
        { ObjectType = 'TRENCH_SPUR_MG_GERMAN_02', Position = { X = 6900, Y = 3800 }, Facing = 90 },
        { ObjectType = 'GRID_PLACE_BARBWIRE_00', Position = { X = -7180, Y = 3000 }, Facing = 270 },
    }
    env.V2_BestAI_PurchaseTrenches(env.PreBattleManager, ai_p, 12000, p313_layout)
    local tr_n, rw_n, mort_n = 0, 0, 0
    for i = 1, #log.spawned_assets do
        local ot = log.spawned_assets[i]
        if string.find(ot, 'FIRING_TRENCH', 1, true) or string.find(ot, 'TRENCH_TRIANGLE_TEST', 1, true) then
            tr_n = tr_n + 1
        elseif string.find(ot, 'RAZORWIRE', 1, true) then
            rw_n = rw_n + 1
        elseif string.find(ot, 'SPUR_MORTAR', 1, true) then
            mort_n = mort_n + 1
        end
    end
    confirm(tr_n == 2, 'P313d Entry buys 2/2 north flag trenches')
    confirm(rw_n >= 1, 'F16 Entry honors Razorwire upgrade')
    confirm(mort_n >= 1, 'F16 Entry converts SOUTH MG spurs to mortars when mortar tech unlocked')

    -- 2. F17 neutral first flag + mirror Get_Players + F12 dead-but-valid own units/trenches + F04 fog
    local menv, m_ai, m_hum, mlog, mobjs = make_env()
    m_hum.faction = 'Faction2'
    mobjs[4].team = 0
    mobjs[#mobjs + 1] = {
        id = 701,
        owner = m_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -5000,
        states = { AR_TYPE_INFANTRY = true, Dead = true },
        hp = 100,
    }
    mobjs[#mobjs + 1] = {
        id = 702,
        owner = m_ai,
        cls = 'Building',
        ot = 'FIRING_TRENCH_BASIC_00',
        x = 0,
        y = -4800,
        states = { Dead = true },
        max_occ = 2,
    }
    mobjs[#mobjs + 1] = {
        id = 703,
        owner = m_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 100,
        y = -5000,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    menv.PGGame.Get_Player_Team_ID = function(p)
        return p == m_ai and 2 or 1
    end
    menv.PGGame.Get_Players = function(set)
        set[1], set[2] = m_ai, m_hum
    end
    menv.PGServer.Can_See_Position = function(_, _, y)
        return y < 1000
    end
    -- Non-caching require (build-17044257 Sandbox.lua:423-438)
    menv.require = function(name)
        if name == 'AI.TGWAI' then
            return true
        end
        package.loaded[name] = nil
        return require(name)
    end
    load_entry(menv)
    menv.InitializeAI(m_ai)
    local mgd = { AIPlayer = m_ai, OffensiveMode = false, IsNotHistorical = true }
    menv.DefenseManager:Init(m_ai, mgd)
    menv.OffenseManager:Init(m_ai, mgd)
    mlog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    mlog.timers[1].fn()
    confirm(menv.V2_BattleCmd_State.own_team == 2, 'F17 uses Get_Player_Team_ID instead of latching team 0')
    for i = 1, #mlog.garrison_orders do
        confirm(mlog.garrison_orders[i].cid ~= 701, 'F12 never orders Dead-but-valid own company')
        confirm(mlog.garrison_orders[i].tid ~= 702, 'F12 never garrisons Dead-but-valid own trench')
    end
    confirm(#mlog.garrison_orders >= 1, 'non-caching Sandbox require still activates Entry cleanly')

    -- 3. F08 Save/Load preserves company_peak_hp & F16 bad V2_BestAI_PurchaseTrenches triggers rollback
    confirm(type(menv.V2_BattleCmd_State.company_peak_hp) == 'table', 'F08 exports company_peak_hp in state')
    menv.V2_BestAI_PurchaseTrenches(nil, nil, 'bad', {})
    confirm(menv.V2_BattleCmd_State.rolled_back == true, 'F16 bad PurchaseTrenches rolls back')
end

test_live_prebattle_deploy_tick_and_saveload()
test_live_fire_support_balloon_tank_and_prebattle()
test_live_acoustic_cb_light_no_tank_and_attack_tank()
test_live_attack_tank_moves_to_enemy_flag()
test_prebattle_rollback_and_gating()
test_historical_tutorial_exclusion_and_delayed_attack_role()
test_p313d_entry_fog_saveload_dead_mirror_and_noncaching_require()
print('test_battlecmd_entry: OK')
