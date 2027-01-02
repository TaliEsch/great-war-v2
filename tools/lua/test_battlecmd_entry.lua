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
            Get_Object_Attribute_Value = function(_, attr)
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
            y = -2400,
            states = { AR_TYPE_INFANTRY = true },
            hp = 100,
        },
        {
            id = 91,
            owner = human_player,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_BRITISH',
            x = 240,
            y = -2420,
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
        stock_pbm_purchase = 0,
        signals = {},
        timers = {},
    }
    local env = build_base_env(ai_player, human_player, objs, log)
    return env, ai_player, human_player, log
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
    local saved_state = env.V2_BattleCmd_State
    local reload_env, reload_ai, reload_hum, _ = make_env()
    reload_env.V2_BattleCmd_State = saved_state
    reload_env.AIData = { AIPlayer = reload_ai, HumanPlayer = reload_hum, IsNotHistorical = true }
    load_entry(reload_env)
    reload_env.V2_BC_Tick()
    confirm(reload_env.V2_BattleCmd_State.elapsed == 2.0, 'reloaded entry hydrates state and resumes ticking')
    confirm(
        reload_env.V2_BattleCmd_State.own_flag_ids[1] == 20 and reload_env.V2_BattleCmd_State.own_team == 2,
        'reloaded entry preserves initial flag IDs and own_team'
    )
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

    -- 3. Delayed OffensiveMode = true reconciles role to 'attack' and buys opening attack infantry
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
    confirm(#alog.reinforcements >= 1, 'attack role buys opening infantry into jump-off staging')
end

local function test_attack_role_live_entry_fog_tanks_deploy_and_saveload()
    local env, ai_p, hum_p, log = make_env()
    ai_p.currency = 600
    ai_p.states = {
        TECH_MECH_OrdersSmokeRounds = true,
        TECH_TWAR_TrenchEngineer_2 = true,
    }
    -- Exact per-type tank attributes: aggregate TankCompanyCount=2 with ONLY GermanM4FCount=1
    local attrs = {
        InfantryCompanyGermanCount = 10,
        TankCompanyCount = 2,
        TankCompanyGermanM4FCount = 1,
    }
    env.PGGame.Get_Object_Attribute_Value = function(_, attr)
        return attrs[attr] or 0
    end
    -- Fog: hide anything with y > 4500 so LOS-only TURRET_MG there stays invisible
    env.PGServer.Can_See_Position = function(_, _, y)
        return (y or 0) <= 4500
    end

    -- Add an attacker tank (must NOT be garrisoned into trenches during deploy) and enemy static works
    local extra_objs = {
        {
            id = 701,
            owner = ai_p,
            cls = 'Company',
            ot = 'COMPANY_TANK_GERMAN_M4',
            x = 0,
            y = -6000,
            hp = 100,
            states = {},
        },
        {
            id = 702,
            owner = ai_p,
            cls = 'Company',
            ot = 'COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00',
            x = -500,
            y = -7500,
            hp = 100,
            states = {},
        },
        {
            id = 703,
            owner = ai_p,
            cls = 'Building',
            ot = 'COMMUNICATION_TRENCH_BASIC_00',
            x = 0,
            y = -5200,
            states = {},
            max_occ = 2,
            occ = 0,
        },
        {
            id = 801,
            owner = hum_p,
            cls = 'Building',
            ot = 'CAPTURE_POINT_ALLIED_01',
            x = 2000,
            y = 4000,
            team = 1,
            states = { CapturePoint = true },
        },
        {
            id = 802,
            owner = hum_p,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = 2000,
            y = 3800,
            states = {},
        },
        -- LOS-only turret in fog (y=5000 > 4500): must be excluded by fog check
        {
            id = 803,
            owner = hum_p,
            cls = 'Building',
            ot = 'TURRET_MG_ALLIES',
            x = 2000,
            y = 5000,
            states = { UnderSuppression = true },
        },
        -- Dead enemy MG spur: must be excluded
        {
            id = 804,
            owner = hum_p,
            cls = 'Building',
            ot = 'TRENCH_SPUR_MG_00',
            x = 2100,
            y = 3900,
            states = { Dead = true },
        },
        -- FORT_MACHINE_GUN visible: must be classified as MG (not AT cannon)
        {
            id = 805,
            owner = hum_p,
            cls = 'Building',
            ot = 'TURRET_FORT_MACHINE_GUN',
            x = 2000,
            y = 3700,
            states = {},
        },
        -- Destructible child wire segment that will be destroyed to create a wire_breaches entry
        {
            id = 806,
            owner = hum_p,
            cls = 'Building',
            ot = 'STRUCTURE_BARB_WIRE_01',
            x = 2000,
            y = 2500,
            states = {},
        },
    }
    local orig_collect = env.PGGame.Collect_Player_Objects
    env.PGGame.Collect_Player_Objects = function(set, player)
        orig_collect(set, player)
        for i = 1, #extra_objs do
            if extra_objs[i].owner == player then
                set[#set + 1] = extra_objs[i]
            end
        end
    end

    load_entry(env)
    env.InitializeAI(ai_p)
    local atk_gd = {
        AIPlayer = ai_p,
        HumanPlayer = hum_p,
        OffensiveMode = true,
        IsNotHistorical = true,
    }
    env.PreBattleManager:Init(atk_gd)
    env.DefenseManager:Init(ai_p, atk_gd)
    env.OffenseManager:Init(ai_p, atk_gd)
    env.DefenseManager:AllocateDefenses({})

    -- Verify deploy_attack_jump_off never ordered tank 701 into a trench
    for i = 1, #log.garrison_orders do
        confirm(log.garrison_orders[i].cid ~= 701, 'attack deploy must skip tank 701')
    end

    -- Start battle phase and run attack ticks (smoke + tank reinforcement + Save/Load)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for _ = 1, 6 do
        env.V2_BC_Tick()
    end
    confirm(type(env.V2_BattleCmd_State.attack) == 'table', 'persists V2_BattleCmd_State.attack')
    confirm(env.V2_BattleCmd_State.attack.axis_id == 801, 'selects live enemy capture point 801')

    -- Verify exact per-type tank selection spawned COMPANY_TANK_GERMAN_M4_F (not nonexistent Sturm or wrong M4)
    local saw_m4f, saw_wrong_tank = false, false
    for i = 1, #log.reinforcements do
        local ot = log.reinforcements[i].ot
        if ot == 'COMPANY_TANK_GERMAN_M4_F' then
            saw_m4f = true
        elseif string.find(ot, 'TANK_', 1, true) then
            saw_wrong_tank = true
        end
    end
    confirm(saw_m4f and not saw_wrong_tank, 'spawns exact per-type tank COMPANY_TANK_GERMAN_M4_F')

    -- Verify fog-hidden turret 803 and dead spur 804 were never shelled, while smoke fired
    local saw_smoke = false
    for i = 1, #log.fire_orders do
        local fo = log.fire_orders[i]
        confirm(fo.y ~= 5000, 'fog-hidden TURRET_MG must not be targeted')
        confirm(fo.x ~= 2100 or fo.y ~= 3900, 'dead MG spur must not be targeted')
        if fo.ability == 'UNIVERSAL_ARTILLERY_SMOKE_SHOT_ATTACK_ABILITY_ITEM' then
            saw_smoke = true
        end
    end
    confirm(saw_smoke, 'attack ticks dispatch smoke screen when smoke tech researched')

    -- Destroy wire 806 and tick again to verify wire breach tracking + live ceasefire + Save/Load hydration
    extra_objs[9].states.Dead = true
    env.V2_BC_Tick()
    confirm(
        type(env.V2_BattleCmd_State.wire_breaches) == 'table' and #env.V2_BattleCmd_State.wire_breaches.ids == 1,
        'persists detected wire breach across Save/Load'
    )

    -- Live campaign ceasefire dispatch via Misc.StartTacticalStrategicGameEvent
    local cf_events = {}
    env.Misc = {
        StartTacticalStrategicGameEvent = function(ev)
            cf_events[#cf_events + 1] = ev
        end,
    }
    env.PGGame.Get_Is_Campaign = function()
        return true
    end
    ai_p.currency = 10
    attrs.InfantryCompanyGermanCount = 0
    attrs.TankCompanyGermanM4FCount = 0
    -- Fast-forward elapsed >= 300s with <= 3 live companies and behind on flags
    local saved_cf = env.V2_BattleCmd_State
    saved_cf.elapsed = 320
    local env_cf, ai_cf, hum_cf = make_env()
    ai_cf.currency = 10
    env_cf.Misc = env.Misc
    env_cf.PGGame.Get_Is_Campaign = function()
        return true
    end
    env_cf.PGGame.Get_Object_Attribute_Value = function()
        return 0
    end
    local orig_cf_collect = env_cf.PGGame.Collect_Player_Objects
    env_cf.PGGame.Collect_Player_Objects = function(set, player)
        orig_cf_collect(set, player)
        if player == hum_cf then
            set[#set + 1] = {
                id = 881,
                owner = hum_cf,
                cls = 'Building',
                ot = 'CAPTURE_POINT_ALLIED_01',
                x = 2000,
                y = 4000,
                team = 1,
                states = { CapturePoint = true },
            }
            set[#set + 1] = {
                id = 882,
                owner = hum_cf,
                cls = 'Building',
                ot = 'CAPTURE_POINT_ALLIED_02',
                x = -2000,
                y = 4000,
                team = 1,
                states = { CapturePoint = true },
            }
        end
    end
    env_cf.V2_BattleCmd_State = saved_cf
    env_cf.AIData = { AIPlayer = ai_cf, HumanPlayer = hum_cf, OffensiveMode = true, IsNotHistorical = true }
    load_entry(env_cf)
    env_cf.V2_BC_Tick()
    confirm(
        #cf_events == 1 and cf_events[1] == 'HARDCHOICE_AI_CEASE_FIRE_AS_GERMANS_00',
        'live_issue_ceasefire dispatches verified campaign ceasefire event'
    )
    confirm(
        env_cf.V2_BattleCmd_State.ceasefire_offered == true,
        'persists ceasefire_offered flag across Save/Load'
    )
    confirm(
        type(env_cf.V2_BattleCmd_State.attack) == 'table' and env_cf.V2_BattleCmd_State.attack.axis_id == 801,
        'attack Save/Load hydration restores axis and continues ticking cleanly'
    )
end

test_live_prebattle_deploy_tick_and_saveload()
test_prebattle_rollback_and_gating()
test_historical_tutorial_exclusion_and_delayed_attack_role()
test_attack_role_live_entry_fog_tanks_deploy_and_saveload()
print('test_battlecmd_entry: OK')
