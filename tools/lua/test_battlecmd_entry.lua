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

local EngineMocks = dofile('tools/lua/engine_mocks.lua')
local host_fixture = dofile('tools/lua/harness.lua')
local ENTRY_PATH = 'mod/Data/luaversions/current/lua/AI/Commander/V2_BattleCmd_Entry.lua'

local function confirm(cond, msg)
    if not cond then
        error('FAIL: ' .. tostring(msg), 2)
    end
end

local function load_in_env(env)
    return function(path)
        local chunk, err = loadfile(path)
        if chunk and env ~= nil then
            setfenv(chunk, env)
        end
        return chunk, err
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
            Collect_Objects_By_Type = function(set, ot_name)
                local target = string.upper(tostring(ot_name or ''))
                for i = 1, #objs do
                    if string.upper(tostring(objs[i].ot or '')) == target then
                        set[#set + 1] = objs[i]
                    end
                end
            end,
            Collect_Objects_By_Classification = function(set, cls_name)
                for i = 1, #objs do
                    if objs[i].cls == cls_name then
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
            Get_Company_Max_Health = function(ref)
                return ref.max_hp or 100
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
            Stop_Timer = function(handle)
                if type(handle) == 'table' then
                    handle.running = false
                end
            end,
            Is_Player_Human = function(p)
                return type(p) == 'table' and p.is_human == true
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
            Order_Company_With_Target_Object = function(comp, ord, tgt)
                confirm(ord == 'Attack', 'expected Attack, got ' .. tostring(ord))
                log.target_orders[#log.target_orders + 1] = {
                    cid = comp.id,
                    ord = ord,
                    tid = tgt and tgt.id or nil,
                }
                return true
            end,
            Set_Company_Formation = function(comp, form)
                log.formations[#log.formations + 1] = { cid = comp.id, form = form }
                return true
            end,
            Retreat_Company = function(comp)
                log.retreats[#log.retreats + 1] = comp.id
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
            Set_Player_Currency = function(p, val)
                if type(p) == 'table' then
                    p.currency = val
                end
                log.set_currency_calls = (log.set_currency_calls or 0) + 1
            end,
            Create_Reinforcement = function(player, obj_type, x, y, target_ref, fail_reason)
                local function fail_reinf(code)
                    if type(fail_reason) == 'table' then
                        fail_reason[0] = code
                    end
                    return nil
                end
                if target_ref ~= nil and (target_ref.occ or 0) >= (target_ref.max_occ or 2) then
                    return fail_reinf('TRENCH_FULL')
                end
                if (player.currency or 0) < 50 then
                    return fail_reinf('DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY')
                end
                player.currency = player.currency - 50
                next_id = next_id + 1
                local rx, ry, tid = x, y, nil
                if target_ref ~= nil then
                    rx, ry, tid = target_ref.x, target_ref.y, target_ref.id
                    target_ref.occ = (target_ref.occ or 0) + 1
                end
                local co = register_obj({
                    id = next_id,
                    owner = player,
                    cls = 'Company',
                    ot = obj_type,
                    x = rx,
                    y = ry,
                    occ_tr = target_ref,
                    states = {},
                    hp = 100,
                })
                log.reinforcements[#log.reinforcements + 1] = {
                    id = co.id,
                    ot = obj_type,
                    x = co.x,
                    y = co.y,
                    trench_id = tid,
                }
                return co
            end,
        },
        Companies = {
            NewList = function(_, name)
                local list = { name = name, items = {} }
                function list:Add(item, behaviors, gameplay_data)
                    self.items[#self.items + 1] = {
                        gameReference = item,
                        behaviors = behaviors,
                        GameplayData = gameplay_data,
                    }
                end
                function list:Count()
                    return #self.items
                end
                function list:GetList()
                    return self.items
                end
                return list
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
            Print = function(_, msg)
                log.prints = log.prints or {}
                log.prints[#log.prints + 1] = tostring(msg)
            end,
            AllocateDefenses = function()
                log.stock_dm_alloc = (log.stock_dm_alloc or 0) + 1
            end,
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
    env.require = EngineMocks.make_sandbox_require(load_in_env(env), 'mod/Data/luaversions/current/lua/', {
        ['AI.TGWAI'] = true,
    })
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
        target_orders = {},
        formations = {},
        retreats = {},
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

local function assert_direct_prebattle_placement_log(log)
    local direct_in_trench = 0
    for i = 1, #log.reinforcements do
        if log.reinforcements[i].trench_id ~= nil then
            direct_in_trench = direct_in_trench + 1
        end
    end
    confirm(
        direct_in_trench >= 4,
        '21867 purchased pre-battle infantry are placed directly into trenches via target_ref'
    )
    for i = 1, #log.garrison_orders do
        local cid = log.garrison_orders[i].cid
        confirm(
            cid ~= 30 and cid ~= 31 and cid ~= 32,
            'own COMPANY_ARTY_* and mission aircraft never receive trench garrison orders'
        )
    end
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
    confirm(#log.reinforcements >= 4, 'pre-battle deployment purchases paid infantry')
    assert_direct_prebattle_placement_log(log)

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

local function add_enemy_trenches(objs, owner, base_id, count)
    for k = 1, count do
        objs[#objs + 1] = {
            id = base_id + k,
            owner = owner,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = -1500 + k * 600,
            y = 1200,
            states = {},
        }
    end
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
        x = -1200,
        y = -1800,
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
    add_enemy_trenches(objs, human_player, 200, 4)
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
        confirm(
            math.abs(log.fire_orders[i].x - -1200) > 200 or math.abs(log.fire_orders[i].y - -1800) > 200,
            'brush-concealed enemy 94 within flag 20 radius never targeted'
        )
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
    -- High #1: attack tanks hold during STAGE_AND_PREP/CALL_OFF and advance toward ENEMY flag (y=4000) in ASSAULT.
    local aenv, a_ai, a_hum, alog, aobjs = make_env()
    local jump_tr2 = {
        id = 13,
        owner = a_ai,
        cls = 'Building',
        ot = 'FIRING_TRENCH_BASIC_00',
        x = 200,
        y = -3000,
        states = {},
        max_occ = 2,
        occ = 0,
    }
    aobjs[#aobjs + 1] = jump_tr2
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
        y = -2900,
        states = { AR_TYPE_TANK_HEAVY = true },
        hp = 100,
    }
    for i = 1, 4 do
        aobjs[#aobjs + 1] = {
            id = 60 + i,
            owner = a_ai,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_GERMAN',
            x = (i <= 2) and 0 or 200,
            y = -3000,
            occ_tr = (i <= 2) and aobjs[2] or jump_tr2,
            states = { AR_TYPE_INFANTRY = true },
            hp = 100,
        }
    end
    load_entry(aenv)
    aenv.InitializeAI(a_ai)
    local agd = { AIPlayer = a_ai, HumanPlayer = a_hum, OffensiveMode = true, IsNotHistorical = true }
    aenv.DefenseManager:Init(a_ai, agd)
    aenv.OffenseManager:Init(a_ai, agd)
    alog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    -- Tick 1: STAGE_AND_PREP -> tank 60 MUST hold back while infantry stage (zero forward move orders)
    alog.timers[1].fn()
    confirm(aenv.V2_BattleCmd_State.attack.phase == 'STAGE_AND_PREP', 'starts in STAGE_AND_PREP')
    for i = 1, #alog.move_orders do
        confirm(alog.move_orders[i].cid ~= 60, 'tank 60 holds during STAGE_AND_PREP')
    end
    -- Advance to the next sector beat: staged infantry transition to ASSAULT -> tank 60 advances toward y=4000
    alog.timers[1].fn()
    alog.timers[1].fn()
    confirm(aenv.V2_BattleCmd_State.attack.phase == 'ASSAULT', 'transitions to ASSAULT with staged wave')
    local moved_to_enemy = false
    for i = 1, #alog.move_orders do
        if alog.move_orders[i].cid == 60 and alog.move_orders[i].y >= 3900 then
            moved_to_enemy = true
        end
    end
    confirm(moved_to_enemy, 'attacking tank advances toward enemy flag (y=4000) in ASSAULT')
    -- CALL_OFF clears axis_x/axis_y and holds tanks (re-owned to c_ai/c_hum so live tick actually inspects tank 60)
    local saved_co = aenv.V2_BattleCmd_State
    saved_co.attack.phase = 'CALL_OFF'
    saved_co.attack.axis_id = nil
    saved_co.attack.axis_x = nil
    saved_co.attack.axis_y = nil
    local cenv, c_ai, c_hum, clog, cobjs = make_env()
    for i = #aobjs - 6, #aobjs do
        local src = aobjs[i]
        local copy = {}
        for k, v in pairs(src) do
            copy[k] = v
        end
        copy.owner = (src.owner == a_ai) and c_ai or c_hum
        cobjs[#cobjs + 1] = copy
    end
    cenv.V2_BattleCmd_State = saved_co
    cenv.AIData = { AIPlayer = c_ai, HumanPlayer = c_hum, OffensiveMode = true, IsNotHistorical = true }
    load_entry(cenv)
    cenv.V2_BC_Tick()
    for i = 1, #clog.move_orders do
        confirm(clog.move_orders[i].cid ~= 60, 'tank 60 holds during CALL_OFF')
    end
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
            id = 704,
            owner = ai_p,
            cls = 'Building',
            ot = 'FIRING_TRENCH_BASIC_00',
            x = 1200,
            y = -3200,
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
    extra_objs[10].states.Dead = true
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
    -- Non-caching require from make_env() (EngineMocks.make_sandbox_require, build-17044257 Sandbox.lua:423-438)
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

    -- 3. F08 Save/Load round-trip hydrates company_peak_hp + F16 bad PurchaseTrenches rolls back
    confirm(type(menv.V2_BattleCmd_State.company_peak_hp) == 'table', 'F08 exports company_peak_hp in state')
    local peak_blob = menv.V2_BattleCmd_State
    peak_blob.company_peak_hp = { [703] = 100 }
    local henv, h_ai, h_hum, hlog, hobjs = make_env()
    hobjs[#hobjs + 1] = {
        id = 703,
        owner = h_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -3000,
        occ_tr = hobjs[2],
        states = { AR_TYPE_INFANTRY = true },
        hp = 30,
    }
    hobjs[#hobjs + 1] = {
        id = 704,
        owner = h_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -6500,
        occ_tr = hobjs[3],
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    henv.V2_BattleCmd_State = peak_blob
    henv.AIData = { AIPlayer = h_ai, HumanPlayer = h_hum, OffensiveMode = false, IsNotHistorical = true }
    load_entry(henv)
    henv.V2_BC_Tick()
    local relief_sent = false
    for i = 1, #hlog.garrison_orders do
        if hlog.garrison_orders[i].cid == 704 and hlog.garrison_orders[i].tid == 11 then
            relief_sent = true
        end
    end
    confirm(relief_sent, 'F08 hydrated company_peak_hp keeps 30/100 unit wounded and triggers relief')

    menv.V2_BestAI_PurchaseTrenches(nil, nil, 'bad', {})
    confirm(menv.V2_BattleCmd_State.rolled_back == true, 'F16 bad PurchaseTrenches rolls back')
end

local function hook_defence_snap_capture(env, sink)
    local orig_req = env.require
    env.require = function(name)
        local loaded = orig_req(name)
        if name ~= 'AI.Commander.V2_BattleCmd_Defence' then
            return loaded
        end
        local wrap = {}
        for k, v in pairs(loaded) do
            wrap[k] = v
        end
        wrap.step_defence = function(cmd, ctx, snap)
            sink.snap = snap
            return loaded.step_defence(cmd, ctx, snap)
        end
        wrap.plan_depth_deployment = function(companies, front_trs, rear_trs, res_id, opts)
            sink.deploy_front = front_trs
            sink.deploy_rear = rear_trs
            return loaded.plan_depth_deployment(companies, front_trs, rear_trs, res_id, opts)
        end
        return wrap
    end
end

local function test_team0_neutral_filter_and_fog_snapshot_assertions()
    -- High #1 (Team 0 on build 17044257) + Medium #4 (Neutral/ally filtered) + F04 (all_trenches & desired_companies)
    local env, ai_p, hum_p, log, objs = make_env()
    local neutral_p = { id = 99, kind = 'Player', faction = 'Neutral', currency = 0, states = {} }
    local ally_p = { id = 98, kind = 'Player', faction = 'Faction2', currency = 0, states = {} }
    objs[4].team = 0
    objs[#objs + 1] = {
        id = 801,
        owner = neutral_p,
        cls = 'CapturePoint',
        ot = 'CP_NEUT',
        x = 4000,
        y = 0,
        states = { CapturePoint = true },
        team = -1,
    }
    objs[#objs + 1] = {
        id = 802,
        owner = hum_p,
        cls = 'Building',
        ot = 'FIRING_TRENCH_BASIC_00',
        x = 0,
        y = 7000,
        states = {},
        max_occ = 2,
    }
    for k = 1, 14 do
        objs[#objs + 1] = {
            id = 810 + k,
            owner = hum_p,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_BRITISH',
            x = 200 * k,
            y = 7200,
            states = { AR_TYPE_INFANTRY = true },
            hp = 100,
        }
    end
    env.PGGame.Get_Player_Team_ID = function(p)
        if p == ai_p or p == ally_p then
            return 0
        end
        return p == hum_p and 1 or -1
    end
    env.PGGame.Get_Players = function(set)
        set[1], set[2], set[3], set[4] = ai_p, ally_p, neutral_p, hum_p
    end
    env.PGServer.Can_See_Position = function(_, _, y)
        return y < 2000
    end
    local team0_sink = {}
    hook_defence_snap_capture(env, team0_sink)
    load_entry(env)
    env.InitializeAI(ai_p)
    local gd = { AIPlayer = ai_p, OffensiveMode = false, IsNotHistorical = true }
    env.DefenseManager:Init(ai_p, gd)
    env.OffenseManager:Init(ai_p, gd)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    log.timers[1].fn()
    confirm(env.V2_BattleCmd_State.own_team == 0, 'High #1 accepts valid build-17044257 Team 0')
    local snap = assert(team0_sink.snap, 'captured live Defence snapshot')
    confirm(snap.enemy_flags_held == 0, 'Medium #4 excludes Neutral player from enemy_flags_held')
    confirm(snap.desired_companies == 16, 'F04 unseen distant enemies do not inflate desired_companies')
    for i = 1, #(snap.all_trenches or {}) do
        confirm(snap.all_trenches[i].id ~= 802, 'F04 unseen enemy trench 802 excluded from all_trenches')
    end
end

local function test_takeover_f01_f02_f03_f10_f11_live()
    local env, ai_player, human_player, log, objs = make_env()
    ai_player.currency = 40
    objs[#objs + 1] = {
        id = 35,
        owner = ai_player,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -6000,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    objs[#objs + 1] = {
        id = 36,
        owner = ai_player,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 200,
        y = -6000,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    local cb_leaks, rpc_leaks = 0, 0
    local cap_fsm = {
        STATE_IDLE = {
            ENTER = function()
                cb_leaks = cb_leaks + 1
            end,
        },
    }
    local comb_fsm = {
        STATE_IDLE = {
            ENTER = function()
                cb_leaks = cb_leaks + 1
            end,
        },
        STATE_COMBAT = {
            ENTER = function()
                cb_leaks = cb_leaks + 1
            end,
        },
    }
    env.CompanyBehaviors = {
        SetBehaviors = function(_, comp_ref, opts)
            return { company = comp_ref, opts = opts, Cleanup = function() end }
        end,
        GetCaptureControlPoint = function()
            return cap_fsm
        end,
        GetEngageCombat = function()
            return comb_fsm
        end,
    }
    env.AIReturnToDefense = function()
        rpc_leaks = rpc_leaks + 1
    end
    env.AISetEventEnabled = function()
        rpc_leaks = rpc_leaks + 1
    end
    env.AIDisableSurrender = function()
        rpc_leaks = rpc_leaks + 1
    end
    env.TGWAI = {
        CheckUnderminingAndPrebattleBombardment = function()
            log.stock_prebattle_check = (log.stock_prebattle_check or 0) + 1
        end,
    }

    load_entry(env)
    env.InitializeAI(ai_player)
    env.AIData = {
        AIPlayer = ai_player,
        HumanPlayer = human_player,
        IsNotHistorical = true,
        Currency_CampaignMinimumSupplement = 100,
    }
    -- F02: stock pre-battle top-up & barrage silenced BEFORE PreBattleManager:Init
    env.PGServer.Set_Player_Currency(ai_player, 100)
    env.PGServer.Queue_Pre_Battle_Artillery_Event(ai_player, 2)
    env.TGWAI:CheckUnderminingAndPrebattleBombardment()
    confirm(ai_player.currency == 40, 'F02: Campaign Supply top-up suppressed')
    confirm(#log.prebattle_bombardments == 0, 'F02: stock pre-battle artillery suppressed')
    confirm((log.stock_prebattle_check or 0) == 0, 'F02: TGWAI pre-battle check suppressed')

    -- F01 & F11: stock CompanyBehaviors (incl. STATE_COMBAT) and global RPCs silenced
    env.PreBattleManager:Init(env.AIData)
    env.DefenseManager:Init(ai_player, env.AIData)
    env.OffenseManager:Init(ai_player, env.AIData)
    env.CompanyBehaviors.GetCaptureControlPoint().STATE_IDLE.ENTER({}, {})
    env.CompanyBehaviors.GetEngageCombat().STATE_COMBAT.ENTER({}, {})
    env.AISetEventEnabled({ Event = 'Wave1', Enabled = true })
    env.AIDisableSurrender({})
    confirm(cb_leaks == 0, 'F01: GetCaptureControlPoint and EngageCombat.STATE_COMBAT silenced')
    confirm(rpc_leaks == 0, 'F11: global RPCs silenced while takeover active')

    -- F03: mid-battle rollback (with AllocateDefenses skipped) populates stock-shaped DefensiveCompanies
    -- with behaviors + GameplayData, deduplicates existing wrapped entries, and stops tick timer.
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(log.timers[1] and log.timers[1].running == true, 'tick timer running')
    env.DefenseManager.Assets.DefensiveCompanies = env.Companies:NewList('Defense')
    env.DefenseManager.Assets.DefensiveCompanies:Add(
        objs[#objs - 1],
        env.CompanyBehaviors:SetBehaviors(objs[#objs - 1], {}),
        env.AIData
    )
    env.PreBattleManager.SpawnAsset = nil
    env.PreBattleManager:PurchaseTrenches(ai_player, 200, {})
    confirm(env.V2_BattleCmd_State.rolled_back == true, 'F03: rollback recorded')
    confirm(log.timers[1].running == false, 'F03: tick timer stopped on rollback')
    local def_list = env.DefenseManager.Assets.DefensiveCompanies
    confirm(def_list ~= nil and def_list:Count() == 2, 'F03: DefensiveCompanies deduped and populated (2)')
    for _, row in pairs(def_list:GetList()) do
        confirm(
            type(row) == 'table'
                and row.gameReference ~= nil
                and type(row.behaviors) == 'table'
                and type(row.GameplayData) == 'table',
            'F03: handoff entries carry stock behaviors and GameplayData'
        )
    end

    -- F10 (pre-battle): human joining before GamePhaseStarted must block run_live_deploy & timer start.
    local penv, p_ai, p_hum, plog = make_env()
    load_entry(penv)
    penv.InitializeAI(p_ai)
    local pgd = { AIPlayer = p_ai, HumanPlayer = p_hum, IsNotHistorical = true }
    penv.DefenseManager:Init(p_ai, pgd)
    penv.OffenseManager:Init(p_ai, pgd)
    p_ai.is_human = true
    plog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(penv.V2_BattleCmd_State.rolled_back == true, 'F10 pre-battle: human seat rolls back')
    confirm(#plog.reinforcements == 0 and #plog.garrison_orders == 0, 'F10 pre-battle: zero deploy orders')
    confirm(#plog.timers == 0, 'F10 pre-battle: tick timer never started for human seat')

    -- F02 + V2_BestAI_PurchaseTrenches shim: commander pre-battle artillery passes through scoped call.
    local senv, s_ai, s_hum, slog, sobjs = make_env()
    s_ai.currency = 1800
    s_ai.states.TECH_MECH_AdvArtillery_1 = true
    s_ai.attrs = { ArtilleryCompanySiegeCount = 2, InfantryCompanyGermanCount = 8 }
    add_enemy_trenches(sobjs, s_hum, 250, 4)
    load_entry(senv)
    senv.InitializeAI(s_ai)
    local sgd = {
        AIPlayer = s_ai,
        HumanPlayer = s_hum,
        OffensiveMode = true,
        IsNotHistorical = true,
        GamePhase = 'GAME_PHASE_PRE_BATTLE',
    }
    senv.PreBattleManager:Init(sgd)
    senv.V2_BestAI_PurchaseTrenches(senv.PreBattleManager, s_ai, 1800, {})
    confirm(
        #slog.prebattle_bombardments == 1,
        'F02: V2_BestAI_PurchaseTrenches allows commander prebattle arty'
    )

    -- F10 (mid-battle): late-joining human player yields control and stops tick timer
    local henv, h_ai, h_hum, hlog = make_env()
    load_entry(henv)
    henv.InitializeAI(h_ai)
    local hgd = { AIPlayer = h_ai, HumanPlayer = h_hum, IsNotHistorical = true }
    henv.DefenseManager:Init(h_ai, hgd)
    henv.OffenseManager:Init(h_ai, hgd)
    hlog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    h_ai.is_human = true
    local before_ord = #hlog.garrison_orders + #hlog.move_orders
    hlog.timers[1].fn()
    confirm(henv.V2_BattleCmd_State.rolled_back == true, 'F10: late-join human rolls back takeover')
    confirm(hlog.timers[1].running == false, 'F10: tick timer stopped for late-join human')
    confirm(#hlog.garrison_orders + #hlog.move_orders == before_ord, 'F10: zero orders issued to human seat')
end

local function test_non_caching_require_matches_game_sandbox()
    local req, stats = EngineMocks.make_sandbox_require(load_in_env(nil), 'mod/Data/luaversions/current/lua/', {
        ['AI.TGWAI'] = true,
    })
    local first = req('AI.Commander.V2_BattleCmd_Takeover')
    local second = req('AI.Commander.V2_BattleCmd_Takeover')
    confirm(type(first) == 'table' and type(second) == 'table', 'sandbox require returns module tables')
    confirm(first ~= second, 'build-17044257 Sandbox:restricted_require returns a fresh table on every call')
    first._non_cache_probe = 123
    confirm(second._non_cache_probe == nil, 'module table mutations must not leak across require calls')
    confirm(stats.calls['AI.Commander.V2_BattleCmd_Takeover'] == 2, 'require count tracks every execution')

    -- Verify nil-returning chunks yield `true` (Sandbox.lua:432-436) without caching.
    local nil_runs = 0
    local nil_req = EngineMocks.make_sandbox_require(function()
        return function()
            nil_runs = nil_runs + 1
            return nil
        end
    end, 'mod/Data/luaversions/current/lua/')
    confirm(nil_req('V2.DummyNil') == true and nil_req('V2.DummyNil') == true, 'nil chunk returns true')
    confirm(nil_runs == 2, 'nil-returning chunk re-executes on every call')

    -- Verify harness.lua sandbox().require delegates to non-caching sandbox require.
    local _, make_sandbox = host_fixture()
    local sb = make_sandbox()
    local sb_a = sb.require('AI.Commander.V2_BattleCmd_Takeover')
    local sb_b = sb.require('AI.Commander.V2_BattleCmd_Takeover')
    confirm(type(sb_a) == 'table' and sb_a ~= sb_b, 'harness sandbox().require returns fresh table per call')
    sb_a._harness_probe = 456
    confirm(sb_b._harness_probe == nil, 'harness sandbox().require does not leak table state')
end

test_non_caching_require_matches_game_sandbox()

local function make_f18_ott_env()
    local env, ai_player, human_player, log, objs = make_env()
    for i = #objs, 1, -1 do
        if objs[i].owner == ai_player and (objs[i].cls == 'Building' or objs[i].cls == 'Trench') then
            table.remove(objs, i)
        end
    end
    ai_player.currency = 500
    ai_player.attrs = { InfantryCompanyGermanCount = 2, WeaponsCompanyGermanCount = 3 }
    objs[#objs + 1] = {
        id = 144,
        owner = human_player,
        cls = 'Company',
        ot = 'COMPANY_Weapons_German',
        x = 0,
        y = -500,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    env.PGGame.Get_Default_Attribute_Value = function(ot, attr)
        if ot == 'COMPANY_Weapons_German' and attr == 'TACTICALPRICE' then
            return 30
        end
        return 0
    end
    local gd = {
        AIPlayer = ai_player,
        HumanPlayer = human_player,
        IsNotHistorical = true,
        ObjectsToTrack = { COMPANY_Weapons_German = 'INFANTRY_STORMTROOPER' },
        PlayerAttributes = { COMPANY_Weapons_German = 'WeaponsCompanyGermanCount' },
    }
    return env, ai_player, human_player, log, gd
end

local function assert_ott_snapshot(snap, label)
    confirm(type(snap) == 'table', label .. ': captured Defence snapshot')
    confirm(snap.corps_stock == 5, label .. ': read_infantry_stock includes OTT extra reserves (2 + 3)')
    local found_wpn = nil
    for i = 1, #(snap.raw_enemies or {}) do
        if snap.raw_enemies[i].id == 144 then
            found_wpn = snap.raw_enemies[i]
        end
    end
    confirm(
        found_wpn ~= nil and found_wpn.is_stormtrooper == false,
        label .. ': OTT Weapons Co not stormtrooper'
    )
end

local function test_f18_hq_fallback_and_ott_wiring()
    -- HQ + trenches absent: prebattle and live reinforcements must anchor at own flag, not (0,0),
    -- and OTT traits + extra reserves must register on both InitializeAI and Save/Load hydration.
    local env, ai_player, _, log, gd = make_f18_ott_env()
    local init_sink = {}
    hook_defence_snap_capture(env, init_sink)
    load_entry(env)
    env.InitializeAI(ai_player)
    env.DefenseManager:Init(ai_player, gd)
    env.OffenseManager:Init(ai_player, gd)
    env.DefenseManager:AllocateDefenses({})
    local pre_count = #log.reinforcements
    confirm(pre_count > 0, 'F18: bought prebattle reinforcements without HQ or trenches')
    for i = 1, pre_count do
        local r = log.reinforcements[i]
        confirm(
            not (r.x == 5 and r.y == 5) and not (r.x == 0 and r.y == 0),
            'F18: prebattle spawn used own flag'
        )
    end
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    log.timers[1].fn()
    assert_ott_snapshot(init_sink.snap, 'F18 init')
    confirm(#log.reinforcements > pre_count, 'F18: live reinforce spawned without HQ or trenches')
    local live_r = log.reinforcements[#log.reinforcements]
    confirm(
        live_r.x == 5 and live_r.y == -2795,
        'F18: live resolve_reinforce_xy without HQ/trenches anchored at last_own_flags[1]'
    )

    -- Save/Load hydration path (ensure_hydrated) must also register OTT traits & extra reserves.
    local renv, _, _, _, rgd = make_f18_ott_env()
    local hyd_sink = {}
    hook_defence_snap_capture(renv, hyd_sink)
    renv.V2_BattleCmd_State = env.V2_BattleCmd_State
    renv.AIData = rgd
    load_entry(renv)
    renv.V2_BC_Tick()
    assert_ott_snapshot(hyd_sink.snap, 'F18 hydrate')
end
local function strip_ai_companies(objs, ai_p)
    for i = #objs, 1, -1 do
        if objs[i].cls == 'Company' and objs[i].owner == ai_p then
            table.remove(objs, i)
        end
    end
end

local function find_build_fill_indices(events)
    local tr_idx, first_reinf_idx, wire_idx = nil, nil, nil
    for i = 1, #events do
        local ev = events[i]
        if ev.kind == 'spawn_asset' and not tr_idx and string.find(ev.ot, 'TRENCH', 1, true) then
            tr_idx = i
        elseif ev.kind == 'reinf' and ev.tr_id ~= nil and not first_reinf_idx then
            first_reinf_idx = i
        elseif ev.kind == 'spawn_asset' and not wire_idx and string.find(ev.ot, 'WIRE', 1, true) then
            wire_idx = i
        end
    end
    return tr_idx, first_reinf_idx, wire_idx
end

local function verify_hydrated_prebattle_idempotency(saved_state, layout)
    local henv, hai, hhum, hlog = make_env()
    hai.currency = 700
    henv.V2_BattleCmd_State = saved_state
    load_entry(henv)
    local hgd = { AIPlayer = hai, HumanPlayer = hhum, OffensiveMode = false, IsNotHistorical = true }
    henv.PreBattleManager:Init(hgd)
    henv.DefenseManager:Init(hai, hgd)
    henv.PreBattleManager:PurchaseTrenches(hai, 700, layout)
    henv.DefenseManager:AllocateDefenses({})
    confirm(
        #hlog.reinforcements == 0 and #hlog.spawned_assets == 0 and hai.currency == 700,
        '21872 hydrated SaveLoad state causes zero double placement or debit'
    )
end

local function boot_live_commander(env, ai_p, hum_p, offensive)
    load_entry(env)
    env.InitializeAI(ai_p)
    local gd =
        { AIPlayer = ai_p, HumanPlayer = hum_p, OffensiveMode = offensive == true, IsNotHistorical = true }
    env.PreBattleManager:Init(gd)
    env.DefenseManager:Init(ai_p, gd)
    env.OffenseManager:Init(ai_p, gd)
    return gd
end

local function test_prebattle_build_then_fill_capacity_and_idempotency()
    local env, ai_p, hum_p, log, objs = make_env()
    ai_p.currency = 1000
    ai_p.attrs = { InfantryCompanyGermanCount = 12 }
    objs[1].x, objs[1].y = 0, -8000
    objs[4].x, objs[4].y = -4000, -4000
    strip_ai_companies(objs, ai_p)
    -- Kept trench 2 has 1 existing occupant (1 free slot left); trench 3 is FULL (2/2)
    objs[2].x, objs[2].y, objs[2].occ, objs[2].max_occ = -4000, -3400, 1, 2
    objs[3].x, objs[3].y, objs[3].occ, objs[3].max_occ = 0, -6800, 2, 2
    local events = {}
    local orig_spawn = env.PreBattleManager.SpawnAsset
    env.PreBattleManager.SpawnAsset = function(self_m, p, row, pers)
        events[#events + 1] = { kind = 'spawn_asset', ot = row.ObjectType }
        return orig_spawn(self_m, p, row, pers)
    end
    local orig_reinf = env.PGServer.Create_Reinforcement
    env.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        events[#events + 1] = { kind = 'reinf', ot = ot, tr_id = tr_ref and tr_ref.id or nil }
        return orig_reinf(p, ot, x, y, tr_ref, fail)
    end
    boot_live_commander(env, ai_p, hum_p, false)
    local layout = {
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 4000, Y = -3400 }, Facing = 90 },
        { ObjectType = 'GRID_PLACE_BARBWIRE_01', Position = { X = 4000, Y = -2900 }, Facing = 90 },
    }
    env.PreBattleManager:PurchaseTrenches(ai_p, 800, layout)
    local tr_idx, first_reinf_idx, wire_idx = find_build_fill_indices(events)
    confirm(
        tr_idx ~= nil and first_reinf_idx ~= nil and tr_idx < first_reinf_idx,
        '21867 build-then-fill places company directly into newly built trench'
    )
    confirm(wire_idx == nil or first_reinf_idx < wire_idx, '21867 fills trench before spending on wire')
    confirm(objs[2].occ == 2, 'kept trench 2 filled to exact capacity (1->2) without double-charging work')
    confirm(objs[3].occ == 2, 'full trench 3 (2/2) never overfilled')
    for i = 1, #log.reinforcements do
        confirm(
            log.reinforcements[i].trench_id ~= nil,
            'every pre-battle infantry placed directly in trench_ref'
        )
        confirm(log.reinforcements[i].trench_id ~= 3, 'full trench 3 never passed to Create_Reinforcement')
    end
    confirm(#log.garrison_orders == 0, 'direct pre-battle trench placement needs 0 walk-in garrison orders')

    -- Repeated PurchaseTrenches + AllocateDefenses + GamePhaseStarted must NOT double-place or double-spend
    env.DefenseManager:AllocateDefenses({})
    local cur_after_deploy = ai_p.currency
    local reinf_after_deploy = #log.reinforcements
    env.PreBattleManager:PurchaseTrenches(ai_p, 800, layout)
    env.DefenseManager:AllocateDefenses({})
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(
        #log.reinforcements == reinf_after_deploy and ai_p.currency == cur_after_deploy,
        '21872 repeated PurchaseTrenches/AllocateDefenses/GamePhaseStarted cause zero double placement or debit'
    )
    confirm(
        env.V2_BattleCmd_State.prebattle_works_done == true
            and env.V2_BattleCmd_State.prebattle_infantry_bought == true,
        '21872 prebattle idempotency flags persisted in V2_BattleCmd_State'
    )
    verify_hydrated_prebattle_idempotency(env.V2_BattleCmd_State, layout)
end

local function test_prebattle_partial_refusal_and_pop_cap()
    local penv, pai, phum, plog, pobjs = make_env()
    pai.currency = 600
    pai.attrs = { InfantryCompanyGermanCount = 8 }
    strip_ai_companies(pobjs, pai)
    local calls = 0
    local orig_p_reinf = penv.PGServer.Create_Reinforcement
    penv.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        calls = calls + 1
        if calls >= 2 then
            fail[0] = 'DIRECT_PLACE_FAILED_REFUSED'
            return nil
        end
        return orig_p_reinf(p, ot, x, y, tr_ref, fail)
    end
    load_entry(penv)
    penv.InitializeAI(pai)
    local pgd = { AIPlayer = pai, HumanPlayer = phum, OffensiveMode = false, IsNotHistorical = true }
    penv.DefenseManager:Init(pai, pgd)
    penv.DefenseManager:AllocateDefenses({})
    confirm(#plog.reinforcements == 1 and pai.currency == 550, 'partial buy records exact 1 creation & 1 debit')

    local cenv, cai, chum, clog, cobjs = make_env()
    cai.currency = 600
    cai.attrs = { InfantryCompanyGermanCount = 8 }
    strip_ai_companies(cobjs, cai)
    cenv.PGGame.Get_Player_Population = function()
        return 30
    end
    cenv.PGGame.Get_Player_Max_Population = function()
        return 30
    end
    load_entry(cenv)
    cenv.InitializeAI(cai)
    cenv.DefenseManager:Init(cai, { AIPlayer = cai, HumanPlayer = chum, IsNotHistorical = true })
    cenv.DefenseManager:AllocateDefenses({})
    confirm(#clog.reinforcements == 0 and cai.currency == 600, 'pop-cap blocks pre-battle spawns with 0 debit')
end

local function test_dynamic_reinforcement_entrance_selection()
    local eenv, eai, ehum, elog, eobjs = make_env()
    eai.currency = 900
    eai.attrs = { InfantryCompanyGermanCount = 10 }
    eobjs[1].x, eobjs[1].y = -5000, -8000
    for i = 1, 6 do
        eobjs[#eobjs + 1] = {
            id = 900 + i,
            owner = eai,
            cls = 'Marker',
            ot = 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT',
            x = -7500 + (i - 1) * 3000,
            y = -9000,
            states = {},
        }
    end
    for i = #eobjs, 1, -1 do
        if string.find(string.upper(eobjs[i].ot or ''), 'TRENCH', 1, true) and eobjs[i].id ~= 1 then
            table.remove(eobjs, i)
        end
    end
    eobjs[#eobjs + 1] = {
        id = 850,
        owner = ehum,
        cls = 'Building',
        ot = 'CAPTURE_POINT',
        x = 7500,
        y = 4000,
        states = { CapturePoint = true },
        team = 1,
    }
    load_entry(eenv)
    eenv.InitializeAI(eai)
    local egd = { AIPlayer = eai, HumanPlayer = ehum, OffensiveMode = true, IsNotHistorical = true }
    eenv.DefenseManager:Init(eai, egd)
    eenv.OffenseManager:Init(eai, egd)
    eenv.DefenseManager:AllocateDefenses({})
    local pre_reinf = #elog.reinforcements
    elog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    eenv.V2_BC_Tick()
    confirm(#elog.reinforcements > pre_reinf, 'attack tick calls mid-battle reinforcement')
    local last_r = elog.reinforcements[#elog.reinforcements]
    confirm(
        math.abs(last_r.x - 7500) <= 20 and last_r.y > -8500 and last_r.y < -2000,
        '21853/54 pulls on-map assembly near eastern REINFORCEMENT_SPAWN_POINT (7500), never off-map -9000 or HQ'
    )

    -- With trenches present (HQ-nearest at -5000,-6800 AND eastern front at 7500,-3400), attack axis wins.
    local tenv, tai, thum, tlog, tobjs = make_env()
    tai.currency = 900
    tai.attrs = { InfantryCompanyGermanCount = 10 }
    tobjs[1].x, tobjs[1].y = -5000, -8000
    tobjs[2].x, tobjs[2].y, tobjs[2].occ, tobjs[2].max_occ = 7500, -3400, 0, 2
    tobjs[3].x, tobjs[3].y, tobjs[3].occ, tobjs[3].max_occ = -5000, -6800, 0, 2
    tobjs[#tobjs + 1] = {
        id = 851,
        owner = thum,
        cls = 'Building',
        ot = 'CAPTURE_POINT',
        x = 7500,
        y = 4000,
        states = { ScoreTrackCapturePoint = true },
        team = 1,
    }
    load_entry(tenv)
    tenv.InitializeAI(tai)
    local tgd = { AIPlayer = tai, HumanPlayer = thum, OffensiveMode = true, IsNotHistorical = true }
    tenv.DefenseManager:Init(tai, tgd)
    tenv.OffenseManager:Init(tai, tgd)
    tenv.DefenseManager:AllocateDefenses({})
    local pre_t = #tlog.reinforcements
    tlog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    tenv.V2_BC_Tick()
    confirm(#tlog.reinforcements > pre_t, 'attack tick with trenches calls mid-battle reinforcement')
    local tr_r = tlog.reinforcements[#tlog.reinforcements]
    confirm(
        math.abs(tr_r.x - 7500) <= 20 and math.abs(tr_r.y + 3400) <= 20,
        'review-H2: attack axis routes mid-battle reinforcement to eastern trench (7500,-3400), not HQ-nearest'
    )
end

local function add_river_a_neutral_magnets(objs, neutral_player)
    local coords = {
        { -6000, -13000 },
        { 0, -13000 },
        { 6000, -13000 },
        { -9500, -4427 },
        { 9500, -7431 },
        { -6000, 13000 },
        { 0, 13000 },
        { 6000, 13000 },
        { -9500, 3842 },
        { 9500, 6052 },
    }
    for i = 1, #coords do
        objs[#objs + 1] = {
            id = 745 + i,
            owner = neutral_player,
            cls = 'Building',
            ot = 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT',
            x = coords[i][1],
            y = coords[i][2],
            states = {},
        }
    end
end

local function test_river_a_neutral_magnets_both_sides()
    -- Lead 21974: all 10 River A magnets belong to third neutral owner ID 1 (neither player 760 nor 768).
    local neutral_p = { id = 1, kind = 'Player', faction = 'Neutral', currency = 0, states = {} }
    local function run_side(hq_y, enemy_x, enemy_y, expect_sign)
        local env, ai_p, hum_p, log, objs = make_env()
        ai_p.id = hq_y < 0 and 760 or 768
        hum_p.id = hq_y < 0 and 768 or 760
        ai_p.currency = 900
        ai_p.attrs = { InfantryCompanyGermanCount = 10 }
        objs[1].x, objs[1].y = 0, hq_y
        objs[1].ot = 'STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT'
        objs[1].states = { HeadQuarters = true, ScoreTrackCapturePointHQ = true }
        for i = #objs, 1, -1 do
            if string.find(string.upper(objs[i].ot or ''), 'TRENCH', 1, true) then
                table.remove(objs, i)
            end
        end
        add_river_a_neutral_magnets(objs, neutral_p)
        objs[#objs + 1] = {
            id = 880,
            owner = hum_p,
            cls = 'Building',
            ot = 'CAPTURE_POINT_ALLIED_01',
            x = enemy_x,
            y = enemy_y,
            states = { ScoreTrackCapturePointA = true },
            team = 1,
        }
        load_entry(env)
        env.InitializeAI(ai_p)
        local gd = { AIPlayer = ai_p, HumanPlayer = hum_p, OffensiveMode = true, IsNotHistorical = true }
        env.DefenseManager:Init(ai_p, gd)
        env.OffenseManager:Init(ai_p, gd)
        env.DefenseManager:AllocateDefenses({})
        local pre = #log.reinforcements
        log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
        env.V2_BC_Tick()
        confirm(#log.reinforcements > pre, 'River A side calls mid-battle reinforcement')
        local r = log.reinforcements[#log.reinforcements]
        confirm(
            (r.y * expect_sign) > 0 and (r.x * enemy_x) > 0,
            'Lead 21974: selects own-half flank magnet owned by neutral ID 1, never enemy map half'
        )
    end
    run_side(-10800, -9000, 4000, -1)
    run_side(10800, 9000, -4000, 1)
end

local function test_multi_built_plus_retained_works_reserve_and_tanks()
    -- Review High #1 (2 built trenches + retained flag trench all filled) + High #3 & Med #1 (reserve floor)
    local env, ai_p, hum_p, log, objs = make_env()
    ai_p.currency = 1400
    ai_p.attrs = { InfantryCompanyGermanCount = 12 }
    strip_ai_companies(objs, ai_p)
    objs[2].x, objs[2].y, objs[2].occ, objs[2].max_occ = 0, -3000, 0, 2
    objs[3].x, objs[3].y, objs[3].occ, objs[3].max_occ = 0, -6500, 2, 2
    boot_live_commander(env, ai_p, hum_p, false)
    local layout = {
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = -2200, Y = -3200 }, Facing = 90 },
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 2200, Y = -3200 }, Facing = 90 },
        { ObjectType = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00', Position = { X = -1200, Y = -7200 }, Facing = 90 },
    }
    env.PreBattleManager:PurchaseTrenches(ai_p, 1200, layout)
    confirm(
        objs[2].occ == 2,
        'review-H1: retained flag trench filled even after 2 newly built trenches (4+ cos)'
    )
    confirm(
        #log.reinforcements >= 6,
        'review-H1: fills both newly built trenches + retained trench (6 companies)'
    )
    confirm(
        ai_p.currency >= (env.V2_BattleCmd_State.prebattle_reserve_floor or 0),
        'review-H3/M1: PurchaseTrenches preserves plan.reserve_floor after works + infantry'
    )
    env.DefenseManager:AllocateDefenses({})
    confirm(
        ai_p.currency >= (env.V2_BattleCmd_State.prebattle_reserve_floor or 0),
        'review-M1: AllocateDefenses respects persisted prebattle_reserve_floor'
    )

    -- Review Medium #3 + Claude 21989: Get_Company_Reinforcement_Limit == 0 blocks infantry,
    -- tank refusal falls through to next eligible tank type, and cap/floor enforced.
    local lenv, lai, lhum, llog, lobjs = make_env()
    lai.currency = 900
    lai.states.TECH_MECH_MechWarfare_1 = true
    lai.attrs = { InfantryCompanyGermanCount = 8, TankCompanySturmCount = 4, TankCompanyGermanM4Count = 4 }
    strip_ai_companies(lobjs, lai)
    lenv.PGServer.Get_Company_Reinforcement_Limit = function(_, ot)
        if string.find(ot, 'TANK', 1, true) then
            return 2, ''
        end
        return 0, 'LIMIT_REACHED'
    end
    local orig_l_reinf = lenv.PGServer.Create_Reinforcement
    lenv.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        if ot == 'COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V' then
            fail[0] = 'TANK_TYPE_REFUSED'
            return {}
        end
        return orig_l_reinf(p, ot, x, y, tr_ref, fail)
    end
    load_entry(lenv)
    lenv.InitializeAI(lai)
    local lgd = { AIPlayer = lai, HumanPlayer = lhum, OffensiveMode = true, IsNotHistorical = true }
    lenv.DefenseManager:Init(lai, lgd)
    lenv.OffenseManager:Init(lai, lgd)
    lenv.DefenseManager:AllocateDefenses({})
    local inf_n, tk_n, m4_n = 0, 0, 0
    for i = 1, #llog.reinforcements do
        if string.find(llog.reinforcements[i].ot, 'TANK', 1, true) then
            tk_n = tk_n + 1
            if llog.reinforcements[i].ot == 'COMPANY_TANK_GERMAN_M4' then
                m4_n = m4_n + 1
            end
        else
            inf_n = inf_n + 1
        end
    end
    confirm(inf_n == 0, 'review-M3: Get_Company_Reinforcement_Limit == 0 blocks infantry spawns')
    confirm(
        tk_n == 2 and m4_n == 2,
        'review-M3/21989: A7V invalid-wrapper refusal falls through cleanly to 2x COMPANY_TANK_GERMAN_M4'
    )
end

local function test_p317a_real_engine_sedan_states_and_stormtrooper_voter()
    -- Claude 21975(a)-(b),(d): real ObjectStates.xml states ONLY (no fake 'HQ'/'CapturePoint'),
    -- real Structure_Faction2_HQ_00_Spawn_Object ('PAWN' collision), Sedan D0 south-facing 269.978 trenches,
    -- and Stormtrooper voter refusal falling through to COMPANY_INFANTRY_GERMAN.
    local env, ai_p, hum_p, log, objs = make_env()
    ai_p.currency = 12000
    ai_p.states = { TECH_TWAR_TrenchEngineer_1 = true }
    ai_p.attrs = { InfantryCompanyStormtrooperCount = 4, InfantryCompanyGermanCount = 12 }
    strip_ai_companies(objs, ai_p)
    objs[1] = {
        id = 47,
        owner = ai_p,
        cls = 'Building',
        ot = 'Structure_Faction2_HQ_00_Spawn_Object',
        x = -940,
        y = 10820,
        states = { HeadQuarters = true, ScoreTrackCapturePointHQ = true, AR_TYPE_TRENCH_HQ = true },
    }
    objs[2] = {
        id = 51,
        owner = ai_p,
        cls = 'Building',
        ot = 'COMMUNICATION_TRENCH_00',
        x = -1200,
        y = 10200,
        states = {},
        max_occ = 2,
        occ = 0,
    }
    objs[3] = {
        id = 52,
        owner = ai_p,
        cls = 'Building',
        ot = 'COMMUNICATION_TRENCH_00',
        x = -600,
        y = 10200,
        states = {},
        max_occ = 2,
        occ = 0,
    }
    objs[4] = {
        id = 28,
        owner = ai_p,
        cls = 'Building',
        ot = 'Capture_Point_German_01',
        x = -7180,
        y = 5900,
        states = { ScoreTrackCapturePoint = true, ScoreTrackCapturePointA = true },
        team = 2,
    }
    objs[#objs + 1] = {
        id = 29,
        owner = ai_p,
        cls = 'Building',
        ot = 'Capture_Point_German_02',
        x = 7660,
        y = 5660,
        states = { ScoreTrackCapturePoint = true, ScoreTrackCapturePointB = true },
        team = 2,
    }
    -- Also verify Claude 21989 trench-tier fallback: if upgraded TRENCH_TRIANGLE_TEST is refused,
    -- SpawnAsset falls back to base FIRING_TRENCH_BASIC_00 with zero hole!
    local orig_spawn = env.PreBattleManager.SpawnAsset
    env.PreBattleManager.SpawnAsset = function(self_m, p, row, pers)
        if string.find(row.ObjectType, 'TRIANGLE_TEST', 1, true) then
            return nil, 'TIER_UNAVAILABLE', 0
        end
        return orig_spawn(self_m, p, row, pers)
    end
    local orig_reinf = env.PGServer.Create_Reinforcement
    env.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        if ot == 'COMPANY_INFANTRY_GERMAN_STORMTROOPER' then
            fail[0] = 'VOTER_MISSING_TECH_INFCOM_FLAMEWARFARE'
            return {}
        end
        return orig_reinf(p, ot, x, y, tr_ref, fail)
    end
    boot_live_commander(env, ai_p, hum_p, false)
    local sedan_layout = {
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = -7180, Y = 3620 }, Facing = 269.97802734375 },
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 7220, Y = 3620 }, Facing = 269.97802734375 },
    }
    local spent = env.PreBattleManager:PurchaseTrenches(ai_p, 6000, sedan_layout)
    confirm(
        spent > 0 and #log.spawned_assets == 2,
        'P317a/21989: buys 2/2 Sedan D0 trenches (falling back to base tier when upgrade refused)'
    )
    confirm(#log.reinforcements >= 4, 'P317a: places German infantry directly into both Sedan D0 trenches')
    for i = 1, #log.reinforcements do
        confirm(
            log.reinforcements[i].ot == 'COMPANY_INFANTRY_GERMAN',
            'P317a/21987: skips Stormtroopers without FlameWarfare and spawns COMPANY_INFANTRY_GERMAN'
        )
    end
end

local function log_contains(prints, needle)
    for i = 1, #(prints or {}) do
        if string.find(prints[i], needle, 1, true) then
            return true
        end
    end
    return false
end

local function test_p317a_total_refusal_backoff_and_zero_company_safety_net()
    -- Claude 21975(b)-(d) + Lead 21987 + Prep 22007:
    -- 1) Invalid non-nil wrapper + fail[0] logs reason, never spams on battle ticks, and unmasked stock
    --    AllocateDefenses -> SpawnDefenders -> SendDefenders chain receives real trench refs and creates IDs!
    local env, ai_p, hum_p, log, objs = make_env()
    ai_p.currency = 12000
    ai_p.attrs = { InfantryCompanyGermanCount = 10 }
    strip_ai_companies(objs, ai_p)
    local attempts, stock_chain = 0, { alloc_trs = 0, spawned = 0, sent = 0 }
    local orig_reinf = env.PGServer.Create_Reinforcement
    local allow_stock_spawn = false
    env.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        if allow_stock_spawn then
            return orig_reinf(p, ot, x, y, tr_ref, fail)
        end
        attempts = attempts + 1
        fail[0] = 'ENGINE_REFUSED_INVALID_WRAPPER'
        return {}
    end
    env.DefenseManager.SpawnDefenders = function()
        stock_chain.spawned = stock_chain.spawned + 1
        allow_stock_spawn = true
        local created = env.PGServer.Create_Reinforcement(ai_p, 'COMPANY_INFANTRY_GERMAN', 0, -3000, nil, {})
        allow_stock_spawn = false
        return { created }
    end
    env.DefenseManager.SendDefenders = function()
        stock_chain.sent = stock_chain.sent + 1
    end
    env.DefenseManager.AllocateDefenses = function(self_dm, trench_list)
        log.stock_dm_alloc = (log.stock_dm_alloc or 0) + 1
        stock_chain.alloc_trs = #(trench_list or {})
        self_dm:SpawnDefenders()
        self_dm:SendDefenders()
    end
    load_entry(env)
    env.InitializeAI(ai_p)
    local gd = { AIPlayer = ai_p, HumanPlayer = hum_p, OffensiveMode = false, IsNotHistorical = true }
    env.DefenseManager:Init(ai_p, gd)
    env.OffenseManager:Init(ai_p, gd)
    env.DefenseManager:AllocateDefenses({})
    confirm(
        (log.stock_dm_alloc or 0) == 1
            and stock_chain.alloc_trs >= 2
            and stock_chain.spawned == 1
            and stock_chain.sent == 1,
        'Prep 22007: safety net runs unmasked stock AllocateDefenses->Spawn/Send with real trench refs'
    )
    confirm(
        #log.reinforcements == 1 and log.reinforcements[1].id ~= nil,
        'Prep 22007: post-call created ID verified'
    )
    confirm(
        env.V2_BattleCmd_State.rolled_back == false,
        'Prep 22007: successful safety-net rescue keeps commander active without rollback'
    )
    confirm(
        log_contains(log.prints, 'ENGINE_REFUSED_INVALID_WRAPPER'),
        '21975(b)/21987: invalid-wrapper fail_reason[0] logged'
    )
    local attempts_after_deploy = attempts
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for _ = 1, 5 do
        env.V2_BC_Tick()
    end
    confirm(
        attempts == attempts_after_deploy,
        '21975(b): blacklisted refused company type is NEVER repeated every second in battle'
    )

    -- 2) Prep 22007/22010 partial-error path: SpawnDefenders creates 1 company (spending 50 Supply) then
    --    SendDefenders throws -> explicit error logged, no double call, newly created ID & Supply delta
    --    assessed and ordered into a trench by run_live_deploy!
    local eenv, eai, ehum, elog, eobjs = make_env()
    eai.currency = 12000
    eai.attrs = { InfantryCompanyGermanCount = 10 }
    strip_ai_companies(eobjs, eai)
    local orig_e_reinf = eenv.PGServer.Create_Reinforcement
    local allow_e_stock = false
    eenv.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        if allow_e_stock then
            return orig_e_reinf(p, ot, x, y, tr_ref, fail)
        end
        fail[0] = 'REFUSED_ALL'
        return {}
    end
    local err_calls, recv_matched = 0, false
    eenv.DefenseManager.SpawnDefenders = function()
        allow_e_stock = true
        local c = eenv.PGServer.Create_Reinforcement(eai, 'COMPANY_INFANTRY_GERMAN', 0, -3000, nil, {})
        allow_e_stock = false
        return { c }
    end
    eenv.DefenseManager.SendDefenders = function()
        error('stock_send_partial_boom')
    end
    eenv.DefenseManager.AllocateDefenses = function(self_dm, _)
        err_calls = err_calls + 1
        recv_matched = (self_dm == eenv.DefenseManager)
        self_dm:SpawnDefenders()
        self_dm:SendDefenders()
    end
    load_entry(eenv)
    eenv.InitializeAI(eai)
    local egd = { AIPlayer = eai, HumanPlayer = ehum, OffensiveMode = false, IsNotHistorical = true }
    eenv.DefenseManager:Init(eai, egd)
    eenv.OffenseManager:Init(eai, egd)
    eenv.DefenseManager:AllocateDefenses({})
    confirm(
        err_calls == 1 and recv_matched and log_contains(elog.prints, 'stock_send_partial_boom'),
        'Prep 22010: partial-error stock chain logs error once with exact receiver identity'
    )
    confirm(
        #elog.reinforcements == 1 and eai.currency == 11950 and #elog.garrison_orders >= 1,
        'Prep 22010: partial-error rescue refreshes snapshot, tracks Supply debit, and garrisons new ID'
    )
end

local function test_prebattle_partial_buy_rollback_and_stock_fallback()
    -- Prep 21876: partial commander prebattle buy -> error -> rollback -> stock fallback (no double deploy)
    local fenv, fai, fhum, flog = make_env()
    fai.currency = 600
    fai.attrs = { InfantryCompanyGermanCount = 6 }
    local orig_f_cur = fenv.PGGame.Get_Player_Currency
    local boom_armed = false
    local orig_f_reinf = fenv.PGServer.Create_Reinforcement
    fenv.PGServer.Create_Reinforcement = function(p, ot, x, y, tr_ref, fail)
        local obj = orig_f_reinf(p, ot, x, y, tr_ref, fail)
        boom_armed = true
        return obj
    end
    fenv.PGGame.Get_Player_Currency = function(p)
        if boom_armed then
            boom_armed = false
            error('simulated_mid_prebattle_boom')
        end
        return orig_f_cur(p)
    end
    boot_live_commander(fenv, fai, fhum, false)
    local flayout = {
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 4000, Y = -3400 }, Facing = 90 },
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = -4000, Y = -3400 }, Facing = 90 },
    }
    fenv.PreBattleManager:PurchaseTrenches(fai, 500, flayout)
    confirm(fenv.V2_BattleCmd_State.rolled_back == true, '21876 mid-prebattle error rolls back cleanly')
    confirm(
        #flog.reinforcements == 1 and fai.currency == 510,
        '21876 preserves exact partial buy (2 tr + 1 co)'
    )
    confirm(flog.stock_pbm_purchase == 1, '21876 rolled-back PurchaseTrenches delegates once to stock fallback')
    local reinf_after_fb = #flog.reinforcements
    local cur_after_fb = fai.currency
    flog.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(
        #flog.reinforcements == reinf_after_fb and fai.currency == cur_after_fb,
        '21876 GamePhaseStarted after rollback never re-runs commander deploy or double-charges Supply'
    )
end

local function list_has_id(rows, target_id)
    for i = 1, #(rows or {}) do
        if rows[i].id == target_id then
            return true
        end
    end
    return false
end

local function test_patch04_static_meta_cache_and_postbattle_timer_stop()
    -- 1) HQ listed AFTER own trenches in objs still computes is_front accurately on the very first
    --    build_live_snapshot() (inside run_live_deploy while RUNTIME.own_hq == nil), and non-combat
    --    objects short-circuit read_static_meta without Classification/Max_Occupation engine calls.
    local env, ai_player, human_player, log, objs = make_env()
    ai_player.currency = 0
    local hq = table.remove(objs, 1)
    objs[#objs + 1] = hq
    objs[#objs + 1] = {
        id = 777,
        owner = human_player,
        cls = 'Building',
        ot = 'DECAL_TRENCH_EFFECT_00',
        x = 0,
        y = 0,
        states = {},
    }
    local calls = { cls = 0, facing = 0, max_occ = 0, non_combat_cls = 0, non_combat_max = 0 }
    local base_cls = env.PGGame.Get_Object_Classification
    local base_facing = env.PGGame.Get_Object_Facing
    local base_max = env.PGGame.Get_Trench_Max_Occupation
    env.PGGame.Get_Object_Classification = function(ref)
        if type(ref) == 'table' and ref.id == 11 then
            calls.cls = calls.cls + 1
        elseif type(ref) == 'table' and ref.id == 777 then
            calls.non_combat_cls = calls.non_combat_cls + 1
        end
        return base_cls(ref)
    end
    env.PGGame.Get_Object_Facing = function(ref)
        if type(ref) == 'table' and ref.id == 11 then
            calls.facing = calls.facing + 1
        end
        return base_facing(ref)
    end
    env.PGGame.Get_Trench_Max_Occupation = function(ref)
        if type(ref) == 'table' and ref.id == 11 then
            calls.max_occ = calls.max_occ + 1
        elseif type(ref) == 'table' and ref.id == 777 then
            calls.non_combat_max = calls.non_combat_max + 1
        end
        return base_max(ref)
    end
    local sink = {}
    hook_defence_snap_capture(env, sink)
    load_entry(env)
    env.InitializeAI(ai_player)
    local gd = { AIPlayer = ai_player, HumanPlayer = human_player, IsNotHistorical = true }
    env.DefenseManager:Init(ai_player, gd)
    env.OffenseManager:Init(ai_player, gd)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(#log.reinforcements == 0, 'patch04: zero cash avoids second snapshot before plan_depth_deployment')
    confirm(
        list_has_id(sink.deploy_front, 11) and not list_has_id(sink.deploy_front, 12),
        'patch04: first-pass HQ-after-trench puts id=11 in front and excludes rear id=12'
    )
    confirm(
        list_has_id(sink.deploy_rear, 12) and not list_has_id(sink.deploy_rear, 11),
        'patch04: first-pass HQ-after-trench sets is_front=false on rear trench id=12'
    )
    confirm(
        calls.non_combat_cls == 0 and calls.non_combat_max == 0,
        'patch04: non-combat decal skips Entry Classification and trench queries'
    )
    log.timers[1].fn()
    confirm(calls.non_combat_max == 0, 'patch04: non-combat decal never triggers trench max_occ query')

    -- 2) Second tick reuses cached static metadata in Entry (0 extra Facing/Max_Occupation calls;
    --    at most 1 Classification call from SupportBridge instead of Entry + SupportBridge).
    local cls_before, facing_before, max_before = calls.cls, calls.facing, calls.max_occ
    confirm(facing_before == 1 and max_before == 1, 'patch04: trench static fields queried once on tick 1')
    log.timers[1].fn()
    confirm(calls.facing == facing_before, 'patch04: cached trench facing avoids repeat engine calls')
    confirm(calls.max_occ == max_before, 'patch04: cached trench max_occ avoids repeat engine calls')
    confirm(calls.cls <= cls_before + 1, 'patch04: Entry reuses cached classification on tick 2')

    -- 3) Recycled ID (new table handle with same oid) invalidates static_meta immediately.
    local recycled_idx = nil
    for i = 1, #objs do
        if objs[i].id == 11 then
            recycled_idx = i
        end
    end
    local idx = assert(recycled_idx, 'patch04: found trench id 11 to recycle')
    objs[idx] = {
        id = 11,
        owner = ai_player,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -3200,
        states = { AR_TYPE_INFANTRY = true },
        hp = 100,
    }
    log.timers[1].fn()
    confirm(
        list_has_id(sink.snap.own_companies, 11),
        'patch04: recycled oid handle invalidates static_meta cache'
    )

    -- 4) Post-battle phase stops tick timer cleanly; pre-battle phase does not.
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    confirm(log.timers[1].running == true, 'patch04: pre-battle phase keeps timer intact')
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE_OVER' })
    confirm(log.timers[1].running == false, 'patch04: post-battle phase stops tick timer')
end

local function make_review_trench(id, owner, y, max_occ, occ)
    return {
        id = id,
        owner = owner,
        cls = 'Building',
        ot = 'FIRING_TRENCH_GERMAN_01',
        x = 0,
        y = y,
        states = {},
        max_occ = max_occ or 2,
        occ = occ or 0,
    }
end

local function make_review_cp(id, owner, ot, y, team)
    return {
        id = id,
        owner = owner,
        cls = 'Building',
        ot = ot,
        x = 0,
        y = y,
        states = { ScoreTrackCapturePoint = true },
        team = team,
    }
end

local function boot_review_sedan_env(currency, attrs, extra_objs, setup_fn)
    local env, ai_player, human_player, log, objs = make_env()
    ai_player.currency = currency
    ai_player.attrs = attrs or { InfantryCompanyGermanCount = 0 }
    objs[1] = {
        id = 1,
        owner = ai_player,
        cls = 'Building',
        ot = 'Structure_Faction2_HQ_00_Spawn_Object',
        x = 0,
        y = -8000,
        states = { HeadQuarters = true },
    }
    for i = #objs, 2, -1 do
        objs[i] = nil
    end
    for i = 1, #(extra_objs or {}) do
        objs[#objs + 1] = extra_objs[i](ai_player, human_player)
    end
    if type(setup_fn) == 'function' then
        setup_fn(env, ai_player, human_player, log, objs)
    end
    load_entry(env)
    env.InitializeAI(2)
    local gd = { AIPlayer = ai_player, HumanPlayer = human_player, IsNotHistorical = true }
    env.AIData = gd
    env.DefenseManager:Init(ai_player, gd)
    env.OffenseManager:Init(ai_player, gd)
    env.PreBattleManager:Init(gd)
    return env, ai_player, human_player, log, objs
end

local function test_review_state_validation_and_entrance_cache()
    -- High #1 + Medium #1: Is_Object_State_String_Valid gates & caches every Is_Object_In_State query
    -- (never calls Is_Object_In_State for 'HQ'/'CapturePoint'/'UnderFire' or any rejected state), and
    -- world entrance scan runs ONCE once own_hq is known instead of re-scanning every 1s tick.
    local rejected = { HQ = true, CapturePoint = true, UnderFire = true, UnderSniperFire = true }
    local valid_calls, state_calls, ent_scan_calls = {}, {}, 0
    local _, _, _, log = boot_review_sedan_env(100, { InfantryCompanyGermanCount = 0 }, {
        function(ai)
            return {
                id = 11,
                owner = ai,
                cls = 'Company',
                ot = 'COMPANY_INFANTRY_GERMAN',
                x = 0,
                y = -3200,
                states = { InCombat = true },
                hp = 100,
            }
        end,
        function(_, hum)
            return make_review_cp(21, hum, 'CAPTURE_POINT_ALLIED_01', 1500, 1)
        end,
    }, function(env)
        env.PGGame.Is_Object_State_String_Valid = function(st)
            valid_calls[st] = (valid_calls[st] or 0) + 1
            return not rejected[st]
        end
        local base_in_state = env.PGGame.Is_Object_In_State
        env.PGGame.Is_Object_In_State = function(ref, st)
            confirm(not rejected[st], 'Is_Object_In_State called on rejected state: ' .. tostring(st))
            state_calls[st] = (state_calls[st] or 0) + 1
            return base_in_state(ref, st)
        end
        local base_by_type = env.PGGame.Collect_Objects_By_Type
        local base_by_cls = env.PGGame.Collect_Objects_By_Classification
        env.PGGame.Collect_Objects_By_Type = function(set, ot)
            ent_scan_calls = ent_scan_calls + 1
            return base_by_type(set, ot)
        end
        env.PGGame.Collect_Objects_By_Classification = function(set, cls)
            ent_scan_calls = ent_scan_calls + 1
            return base_by_cls(set, cls)
        end
    end)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    local scans_after_start = ent_scan_calls
    confirm(scans_after_start >= 1, 'entrance scan runs on initial snapshot')
    log.timers[1].fn()
    local dead_valid_after_t1 = valid_calls.Dead or 0
    confirm(dead_valid_after_t1 >= 1, 'Is_Object_State_String_Valid checked on first tick')
    log.timers[1].fn()
    log.timers[1].fn()
    confirm(
        ent_scan_calls == scans_after_start,
        'cached entrances prevent repeated world scans on every 1s tick'
    )
    confirm(
        (valid_calls.HQ or 0) == 0
            and (valid_calls.CapturePoint or 0) == 0
            and (valid_calls.UnderFire or 0) == 0,
        'non-existent legacy states HQ/CapturePoint/UnderFire are never queried'
    )
    confirm(
        (valid_calls.UnderSniperFire or 0) <= 1 and (state_calls.UnderSniperFire or 0) == 0,
        'rejected state checked at most once via Is_Object_State_String_Valid and never passed to Is_Object_In_State'
    )
    confirm(
        (valid_calls.Dead or 0) == dead_valid_after_t1,
        'Is_Object_State_String_Valid result is cached with 0 repeat calls on subsequent ticks'
    )
end

local function test_review_transient_refusal_recovery_limit_log_and_floor()
    -- High #2 + Low #1: DIRECT_PLACE_FAILED_TRENCH_FULL, DIRECT_PLACE_FAILED_INVALID_TARGET, and
    -- temporary LIMIT_ZERO never permanently blacklist COMPANY_INFANTRY_GERMAN; limit=0 logs once.
    local printed, lim_val = {}, 0
    local scripted_errs = {
        'DIRECT_PLACE_FAILED_TRENCH_FULL',
        'DIRECT_PLACE_FAILED_INVALID_TARGET',
    }
    local _, _, _, log = boot_review_sedan_env(800, { InfantryCompanyGermanCount = 6 }, {
        function(ai)
            return make_review_trench(11, ai, -2000, 2, 0)
        end,
        function(ai)
            return make_review_cp(21, ai, 'CAPTURE_POINT_GERMAN_01', -2800, 2)
        end,
    }, function(env)
        env.DefenseManager.Print = function(_, msg)
            printed[#printed + 1] = tostring(msg)
        end
        env.PGServer.Get_Company_Reinforcement_Limit = function(_, unit)
            if unit == 'COMPANY_INFANTRY_GERMAN' then
                return lim_val, lim_val == 0 and 'POP_CAP_TEMP' or nil
            end
            return 0, 'UNAVAILABLE_VARIANT'
        end
        local raw_create = env.PGServer.Create_Reinforcement
        env.PGServer.Create_Reinforcement = function(p, ot, x, y, tr, fail_tbl)
            if #scripted_errs > 0 then
                local e = table.remove(scripted_errs, 1)
                if type(fail_tbl) == 'table' then
                    fail_tbl[0] = e
                end
                return nil
            end
            return raw_create(p, ot, x, y, tr, fail_tbl)
        end
    end)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    -- 3 ticks while limit=0 -> logs once per (unit, reason), does NOT blacklist German infantry.
    log.timers[1].fn()
    log.timers[1].fn()
    log.timers[1].fn()
    local lim_logs = 0
    for i = 1, #printed do
        if
            string.find(printed[i], 'V2_BC limit=0: type=COMPANY_INFANTRY_GERMAN reason=POP_CAP_TEMP', 1, true)
            ~= nil
        then
            lim_logs = lim_logs + 1
        end
    end
    confirm(lim_logs == 1, 'limit=0 log deduplicated to 1 entry per (unit, reason)')
    -- Now pop cap clears: next 2 calls hit DIRECT_PLACE_FAILED_TRENCH_FULL & INVALID_TARGET, 3rd succeeds!
    lim_val = 4
    log.timers[1].fn()
    log.timers[1].fn()
    log.timers[1].fn()
    confirm(
        #log.reinforcements >= 1 and log.reinforcements[1].ot == 'COMPANY_INFANTRY_GERMAN',
        'German infantry recovers and spawns after transient LIMIT_ZERO, TRENCH_FULL, and INVALID_TARGET'
    )

    -- Medium #2: tight-Supply prebattle keeps plan.comms & plan.firepower from breaking plan.reserve_floor.
    local env2, ai2, _, log2 = boot_review_sedan_env(340, { InfantryCompanyGermanCount = 6 }, {
        function(ai)
            return make_review_cp(21, ai, 'CAPTURE_POINT_GERMAN_01', -2800, 2)
        end,
    })
    local layout = {
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 0, Y = -2200 }, Facing = 90 },
        { ObjectType = 'FIRING_TRENCH_BASIC_00', Position = { X = 600, Y = -2200 }, Facing = 90 },
        { ObjectType = 'COMMUNICATION_TRENCH_00', Position = { X = 300, Y = -2200 }, Facing = 0 },
        { ObjectType = 'TRENCH_SPUR_MG_GERMAN_01', Position = { X = 200, Y = -2200 }, Facing = 90 },
    }
    env2.PreBattleManager:PurchaseTrenches(ai2, 340, layout)
    local floor = tonumber(env2.V2_BattleCmd_State and env2.V2_BattleCmd_State.prebattle_reserve_floor) or 0
    confirm(floor > 0, 'prebattle_reserve_floor persisted on tight Supply')
    local spawned_comms_or_fp = 0
    for i = 1, #log2.spawned_assets do
        local ot = tostring(log2.spawned_assets[i].ObjectType or '')
        if string.find(ot, 'COMMUNICATION_TRENCH', 1, true) or string.find(ot, 'SPUR_MG', 1, true) then
            spawned_comms_or_fp = spawned_comms_or_fp + 1
        end
    end
    confirm(
        (ai2.currency or 0) >= floor or spawned_comms_or_fp == 0,
        'COMMUNICATION_TRENCH_00 and firepower in spawn_planned_list respect plan.reserve_floor on tight Supply'
    )
end

local function test_gap3_dynamic_mod_and_ott_company_roster()
    local env, ai_player, _, log, objs = boot_review_sedan_env(1500, {
        InfantryCompanyCount = 0,
        InfantryCompanyGermanCount = 0,
        InfantryCompanyBritishCount = 9,
        ModPioneerCount = 2,
        OttWeaponsCount = 2,
        OttNoAttrCount = 2,
        ModLightTankCount = 2,
        WrongFactionCount = 5,
    }, {
        function(ai)
            return make_review_trench(11, ai, -2000, 2, 0)
        end,
        function(_, hum)
            return make_review_cp(21, hum, 'CAPTURE_POINT_ALLIED_01', 1500, 1)
        end,
    }, function(e)
        e.PGGame.Get_Is_Campaign = function()
            return true
        end
        e.ModCompanyData = {
            {
                Faction = 'Faction2',
                CompanyName = 'COMPANY_INFANTRY_MOD_PIONEER',
                Type = 'INFANTRY',
                CountAttribute = 'ModPioneerCount',
            },
            {
                Faction = 'Faction2',
                CompanyName = 'COMPANY_INFANTRY_OTT_NOATTR',
                Type = 'INFANTRY',
                CountAttribute = nil,
            },
            {
                Faction = 'Faction2',
                CompanyName = 'COMPANY_TANK_MOD_STURMPANZER',
                Type = 'TANK',
                CountAttribute = 'ModLightTankCount',
            },
            {
                Faction = 'Faction1',
                CompanyName = 'COMPANY_INFANTRY_WRONG_FACTION',
                Type = 'INFANTRY',
                CountAttribute = 'WrongFactionCount',
            },
        }
    end)
    env.AIData.OffensiveMode = true
    env.AIData.ObjectsToTrack = {
        COMPANY_WEAPONS_GERMAN = 'INFANTRY',
        COMPANY_INFANTRY_BRITISH = 'INFANTRY',
        COMPANY_INFANTRY_WRONG_FACTION = 'INFANTRY',
    }
    env.AIData.PlayerAttributes = {
        COMPANY_Weapons_German = 'OttWeaponsCount',
        COMPANY_INFANTRY_OTT_NOATTR = 'OttNoAttrCount',
        COMPANY_INFANTRY_BRITISH = 'InfantryCompanyBritishCount',
        COMPANY_INFANTRY_WRONG_FACTION = 'WrongFactionCount',
        InfantryCompanyCount = 'InfantryCompanyCount',
    }
    env.PGServer.Get_Company_Reinforcement_Limit = nil
    env.DefenseManager:AllocateDefenses({})
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for _ = 1, 3 do
        log.timers[1].fn()
    end
    local saw_mod_inf, saw_mod_tank, saw_wrong, saw_enemy_stock = false, false, false, false
    for i = 1, #log.reinforcements do
        local ot = log.reinforcements[i].ot
        if ot == 'COMPANY_INFANTRY_MOD_PIONEER' then
            saw_mod_inf = true
        elseif ot == 'COMPANY_TANK_MOD_STURMPANZER' then
            saw_mod_tank = true
        elseif ot == 'COMPANY_INFANTRY_WRONG_FACTION' then
            saw_wrong = true
        elseif ot == 'COMPANY_INFANTRY_BRITISH' then
            saw_enemy_stock = true
        end
    end
    confirm(saw_mod_inf, 'gap3: ModCompanyData custom infantry spawned for matching faction')
    confirm(saw_mod_tank, 'gap3: ModCompanyData custom tank spawned for matching faction')
    confirm(not saw_wrong, 'gap3: wrong-faction ModCompanyData unit never spawned even via PlayerAttributes')
    confirm(not saw_enemy_stock, 'gap3: opposing-faction stock unit in PlayerAttributes never spawned')
    ai_player.attrs.ModPioneerCount = 0
    local before_noattr = #log.reinforcements
    for _ = 1, 3 do
        log.timers[1].fn()
    end
    local saw_noattr = false
    for i = before_noattr + 1, #log.reinforcements do
        if log.reinforcements[i].ot == 'COMPANY_INFANTRY_OTT_NOATTR' then
            saw_noattr = true
        end
    end
    confirm(
        saw_noattr,
        'gap3: ModCompanyData row with CountAttribute=nil backfills attr from AIData.PlayerAttributes'
    )
    ai_player.attrs.OttNoAttrCount = 0
    strip_ai_companies(objs, ai_player)
    ai_player.currency = 1500
    local before_n = #log.reinforcements
    for _ = 1, 6 do
        log.timers[1].fn()
    end
    local saw_ott = false
    for i = before_n + 1, #log.reinforcements do
        if log.reinforcements[i].ot == 'COMPANY_Weapons_German' then
            saw_ott = true
        end
    end
    confirm(saw_ott, 'gap3: mixed-case COMPANY_Weapons_German matches uppercase ObjectsToTrack and spawns')
end

local function test_gap1_attack_target_skirmish_and_offmap_retreat()
    local tr_own, can_see_enemies = nil, true
    local env, _, _, log, objs = boot_review_sedan_env(100, { InfantryCompanyGermanCount = 0 }, {
        function(ai)
            tr_own = {
                id = 11,
                owner = ai,
                cls = 'Building',
                ot = 'FIRING_TRENCH_GERMAN_01',
                x = 0,
                y = -1500,
                states = {},
                max_occ = 1,
                occ = 1,
            }
            return tr_own
        end,
        function(_, hum)
            return {
                id = 12,
                owner = hum,
                cls = 'Building',
                ot = 'CAPTURE_POINT_ALLIED_01',
                x = 0,
                y = 1500,
                states = { ScoreTrackCapturePoint = true },
                team = 1,
            }
        end,
        function(ai)
            return {
                id = 20,
                owner = ai,
                cls = 'Company',
                ot = 'COMPANY_INFANTRY_GERMAN',
                x = 0,
                y = -1200,
                states = {},
                hp = 100,
                max_hp = 100,
            }
        end,
        function(ai)
            return {
                id = 21,
                owner = ai,
                cls = 'Company',
                ot = 'COMPANY_INFANTRY_GERMAN',
                x = 0,
                y = -1500,
                occ_tr = tr_own,
                states = {},
                hp = 12,
                max_hp = 100,
            }
        end,
        function(_, hum)
            return {
                id = 30,
                owner = hum,
                cls = 'Building',
                ot = 'TURRET_MG_VICKERS',
                x = 0,
                y = 600,
                states = {},
                hp = 100,
            }
        end,
        function(_, hum)
            return {
                id = 31,
                owner = hum,
                cls = 'Company',
                ot = 'COMPANY_INFANTRY_BRITISH',
                x = 100,
                y = 500,
                states = {},
                hp = 100,
                max_hp = 100,
            }
        end,
        function(ai)
            return {
                id = 22,
                owner = ai,
                cls = 'Company',
                ot = 'COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V',
                x = -300,
                y = -1200,
                states = { AR_TYPE_TANK = true },
                hp = 100,
                max_hp = 100,
            }
        end,
    }, function(e)
        e.PGGame.Get_Is_Campaign = function()
            return true
        end
        e.PGServer.Can_See_Position = function(_, _, y)
            if y and y > 0 then
                return can_see_enemies
            end
            return true
        end
    end)
    env.AIData.OffensiveMode = true
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    log.timers[1].fn()
    confirm(#log.target_orders == 1, 'gap1: explicit Order_Company_With_Target_Object(Attack) issued')
    confirm(
        log.target_orders[1].cid == 20 and log.target_orders[1].tid == 30,
        'gap1: forward infantry #20 explicitly targets visible enemy MG turret #30'
    )
    local saw_inf_skirmish, saw_tank_skirmish = false, false
    for i = 1, #log.formations do
        if log.formations[i].cid == 20 and log.formations[i].form == 'Skirmish' then
            saw_inf_skirmish = true
        elseif log.formations[i].cid == 22 then
            saw_tank_skirmish = true
        end
    end
    confirm(saw_inf_skirmish, 'gap1: infantry receives Skirmish formation')
    confirm(not saw_tank_skirmish, 'gap1: tanks never receive infantry Skirmish formation')
    confirm(
        #log.retreats == 1 and log.retreats[1] == 21,
        'gap1: wounded company #21 (12/100 via Get_Company_Max_Health) retreats off-map'
    )
    confirm(
        #log.ungarrison_orders >= 1 and log.ungarrison_orders[1] == 21,
        'gap1: garrisoned wounded company #21 ungarrisons before Retreat_Company'
    )
    -- Subsequent ticks: enemy #30/#31 re-enter fog (and #23 arrives in the open); no fogged
    -- Order_Company_With_Target_Object leak and no duplicate Retreat_Company for #21!
    can_see_enemies = false
    objs[#objs + 1] = {
        id = 23,
        owner = env.AIData.AIPlayer,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 50,
        y = -1100,
        states = {},
        hp = 100,
        max_hp = 100,
    }
    for _ = 1, 4 do
        log.timers[1].fn()
    end
    confirm(
        #log.target_orders == 1,
        'gap1: fogged enemy #30/#31 never receives Order_Company_With_Target_Object on later ticks'
    )
    confirm(#log.retreats == 1, 'gap1: Retreat_Company fires once per shattered company across ticks')
end

local function test_gap04_live_snapshot_trenched_and_enemy_trench_meta()
    local env, ai, hum, log, objs = make_env()
    ai.currency = 2500
    ai.states.TECH_AIRSUP_MissionHarrass = true
    ai.states.TECH_MECH_TimedExplShells = true
    ai.attrs = {
        InfantryCompanyGermanCount = 6,
        AircraftWingGermanCount = 2,
        ArtilleryCompanyHeavyCount = 1,
    }
    -- Strip default enemy objects so we control exact visibility, trench tiers, and open vs entrenched clumps.
    for i = #objs, 1, -1 do
        if objs[i].owner == hum then
            table.remove(objs, i)
        end
    end
    objs[#objs + 1] = {
        id = 698,
        owner = hum,
        cls = 'CapturePoint',
        ot = 'CAPTURE_POINT_ALLIED_01',
        x = 0,
        y = 1800,
        states = { ScoreTrackCapturePoint = true },
        team = 1,
    }
    objs[#objs + 1] = {
        id = 699,
        owner = hum,
        cls = 'Building',
        ot = 'Structure_Faction1_HQ_00_Spawn_Object',
        x = 0,
        y = 5000,
        states = { HeadQuarters = true },
    }
    -- Add a live heavy battery + 3 staged infantry (outside FF radius) so Attack immediately runs PREP fire support.
    objs[#objs + 1] = {
        id = 700,
        owner = ai,
        cls = 'Company',
        ot = 'COMPANY_ARTY_GERMAN_HOWITZER_00',
        x = 0,
        y = -5000,
        hp = 100,
        states = { AR_TYPE_ARTILLERY_HEAVY = true },
    }
    for k = 1, 3 do
        objs[#objs + 1] = {
            id = 690 + k,
            owner = ai,
            cls = 'Company',
            ot = 'COMPANY_INFANTRY_GERMAN',
            x = (k - 2) * 120,
            y = -2800,
            hp = 100,
            states = { AR_TYPE_INFANTRY = true },
        }
    end
    local tr_bunker = {
        id = 701,
        owner = hum,
        cls = 'Building',
        ot = 'TRENCH_RESERVE_BUNKER_01',
        x = 0,
        y = 1200,
        states = {},
    }
    local tr_l2 = {
        id = 702,
        owner = hum,
        cls = 'Building',
        ot = 'TRENCH_TRIANGLE_TEST_ALLIES_01',
        x = 100,
        y = 1300,
        states = {},
    }
    local tr_fog = {
        id = 703,
        owner = hum,
        cls = 'Building',
        ot = 'TRENCH_FRONT_LINE_ALLIES_01',
        x = -100,
        y = 5500,
        states = {},
    }
    local tr_soft_vis = {
        id = 704,
        owner = hum,
        cls = 'Building',
        ot = 'TRENCH_FRONT_LINE_ALLIES_01',
        x = 200,
        y = 1800,
        states = {},
    }
    objs[#objs + 1] = tr_bunker
    objs[#objs + 1] = tr_l2
    objs[#objs + 1] = tr_fog
    objs[#objs + 1] = tr_soft_vis
    -- 3 entrenched enemy infantry in tr_bunker (must be tagged trenched=true and NOT steal anti_clump!)
    -- + 2 open enemy infantry at (1800, 1500) (must win anti_clump!).
    objs[#objs + 1] = {
        id = 711,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH_00',
        x = 0,
        y = 1200,
        occ_tr = tr_bunker,
        hp = 100,
        states = {},
    }
    objs[#objs + 1] = {
        id = 712,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH_00',
        x = 40,
        y = 1210,
        occ_tr = tr_bunker,
        hp = 100,
        states = {},
    }
    objs[#objs + 1] = {
        id = 713,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH_00',
        x = -40,
        y = 1190,
        occ_tr = tr_bunker,
        hp = 100,
        states = {},
    }
    objs[#objs + 1] = {
        id = 714,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH_00',
        x = 1800,
        y = 1500,
        hp = 100,
        states = {},
    }
    objs[#objs + 1] = {
        id = 715,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH_00',
        x = 1860,
        y = 1520,
        hp = 100,
        states = {},
    }
    env.PGServer.Can_See_Position = function(_, _, y)
        return y <= 3500
    end
    load_entry(env)
    env.InitializeAI(ai)
    local gd = { AIPlayer = ai, HumanPlayer = hum, OffensiveMode = true, IsNotHistorical = true }
    env.DefenseManager:Init(ai, gd)
    env.OffenseManager:Init(ai, gd)
    env.DefenseManager:AllocateDefenses({})
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for _ = 1, 25 do
        log.timers[1].fn()
    end
    local saw_harass_soft, saw_airburst_open = false, false
    for _, r in ipairs(log.reinforcements or {}) do
        if string.find(string.upper(tostring(r.ot or '')), 'HARASS', 1, true) then
            confirm(
                r.x == 200 and r.y == 1800,
                'Entry snapshot tier/is_concrete/visible lets trench_harass skip bunker/L2/fog and hit soft L1 704'
            )
            saw_harass_soft = true
        end
    end
    for _, f in ipairs(log.fire_orders or {}) do
        if string.find(string.upper(tostring(f.ability or '')), 'AIR_BURST', 1, true) then
            confirm(
                f.x >= 1700,
                'Entry snapshot trenched=true stops entrenched 3-stack from stealing anti_clump from open 2-stack'
            )
            saw_airburst_open = true
        end
    end
    confirm(saw_harass_soft, 'live Entry tick launched trench harassment on visible soft L1 trench 704')
    confirm(saw_airburst_open, 'live Entry tick fired airburst on open infantry clump at (1800, 1500)')
end

local function test_gap7_gap10_gap11_live_entry_real_calling_conventions()
    local env, ai, hum, log, objs = make_env()
    ai.currency = 2200
    local diff_reads = 0
    local events = {}
    local t_now = 0.0
    env.PGGame.Get_Game_Time = function()
        return t_now
    end
    env.PGGame.Get_Is_Campaign = function()
        return true
    end
    env.PGGame.Get_Campaign_Difficulty = function()
        diff_reads = diff_reads + 1
        return 3
    end
    env.PGGame.Get_Campaign_Custom_Difficulty_BattleTimeLimit = function()
        return 20
    end
    env.PGGame.Get_Capture_Point_Capturing_Team = function(o)
        return o.capturing_team
    end
    env.PGGame.Get_Capture_Point_Progress = function(o)
        return o.cp_progress or 100
    end
    env.PGGame.Get_Capture_Point_Max_Value = function()
        return 100
    end
    env.PGGame.Get_Object_Name = function(o)
        return o.name or o.ot or ''
    end
    env.Misc = env.Misc or {}
    env.Misc.StartTacticalStrategicGameEvent = function(name)
        events[#events + 1] = name
        return true
    end
    local function noop_rpc(_) end
    env.AIRallyUnits = noop_rpc
    env.AISendAttack = noop_rpc
    env.AISetTargetingPriorities = noop_rpc
    env.AIDisableSurrender = noop_rpc
    env.AIReturnToDefense = noop_rpc
    env.AIContinueAttacking = noop_rpc
    env.OffenseManager.ManualAttack = function(_, _) end
    -- Add a friendly defending tank (id=825) + visible enemy breakthrough (id=835).
    objs[#objs + 1] = {
        id = 825,
        owner = ai,
        cls = 'Company',
        ot = 'COMPANY_TANK_GERMAN_M4',
        x = 200,
        y = -2400,
        hp = 100,
        states = { AR_TYPE_TANK_HEAVY = true },
    }
    objs[#objs + 1] = {
        id = 835,
        owner = hum,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_BRITISH',
        x = 0,
        y = -900,
        hp = 100,
        states = { AR_TYPE_INFANTRY = true },
    }
    load_entry(env)
    env.InitializeAI(ai)
    confirm(diff_reads >= 1, 'live Entry reads PGGame.Get_Campaign_Difficulty on boot')

    local gd = { AIPlayer = ai, HumanPlayer = hum, OffensiveMode = false, IsNotHistorical = true }
    env.DefenseManager:Init(ai, gd)
    env.OffenseManager:Init(ai, gd)
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for i = 1, 4 do
        t_now = i
        log.timers[1].fn()
    end
    local tank_ordered = false
    for i = 1, #log.move_orders do
        if log.move_orders[i].cid == 825 then
            tank_ordered = true
        end
    end
    confirm(tank_ordered, 'live Entry defending tank 825 ordered against breakthrough 835')

    -- Real calling conventions for allied/map-script RPCs + direct OffenseManager colon calls.
    local rally_pt = { x = -1800, y = -2200 }
    env.AIRallyUnits({ ForceName = 'AllyRally', RallyTarget = rally_pt, AnyInfantryCount = 2 })
    env.OffenseManager:ManualAttack({
        ForceName = 'AllyPush',
        Target = { x = 0, y = 1400 },
        AnyInfantryCount = 2,
    })
    env.AISetTargetingPriorities({ CAPTURE_POINT_ALLIED_01 = 5.0 })
    env.AIDisableSurrender()
    log.timers[1].fn()
    local saved = env.V2_BattleCmd_State
    confirm(
        saved and saved.cmd and saved.cmd.diplomacy and saved.cmd.diplomacy.surrender_disabled == true,
        'AIDisableSurrender persisted in SaveLoad state'
    )
    confirm(
        saved.cmd.difficulty == 'Hard' and saved.cmd.difficulty_index == 3,
        'Hard difficulty persisted in SaveLoad state'
    )

    -- Collapse defender (0 companies, 0 flags, 0 supply) at t>=300 -> defensive ceasefire.
    ai.currency = 0
    ai.attrs = { InfantryCompanyGermanCount = 0 }
    for i = #objs, 1, -1 do
        local o = objs[i]
        if o.owner == ai and (o.cls == 'Company' or o.cls == 'CapturePoint') then
            table.remove(objs, i)
        end
    end
    t_now = 320.0
    log.timers[1].fn()
    confirm(
        #events == 1 and events[1] == 'HARDCHOICE_AI_CEASE_FIRE_AS_GERMANS_00',
        'collapsed defender with AIDisableSurrender offers defensive ceasefire'
    )
    -- Re-offer cooldown blocks repeat at t=450, then re-offers at t=630.
    t_now = 450.0
    log.timers[1].fn()
    confirm(#events == 1, 're-offer cooldown prevents duplicate offer at t=450')
    t_now = 630.0
    log.timers[1].fn()
    confirm(#events == 2, 're-offers cleanly after 300s cooldown at t=630')
end

local function test_pr1310_saveload_clock_and_last_tick_t()
    -- Save/Load preserves battle_start_game_time (non-zero deployment clock) and last_tick_t.
    local sl_env, sl_ai, sl_hum, sl_log = make_env()
    local sl_t = 45.0
    sl_env.PGGame.Get_Game_Time = function()
        return sl_t
    end
    load_entry(sl_env)
    sl_env.InitializeAI(sl_ai)
    local sl_gd = { AIPlayer = sl_ai, HumanPlayer = sl_hum, OffensiveMode = false, IsNotHistorical = true }
    sl_env.DefenseManager:Init(sl_ai, sl_gd)
    sl_env.OffenseManager:Init(sl_ai, sl_gd)
    sl_log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    sl_t = 48.0
    sl_log.timers[1].fn()
    local sl_saved = sl_env.V2_BattleCmd_State
    confirm(
        sl_saved.battle_start_game_time == 45.0 and sl_saved.last_tick_t == 3.0,
        'SaveLoad persists battle_start_game_time=45 and last_tick_t=3'
    )
    local sl_env3 = make_env()
    sl_env3.V2_BattleCmd_State = sl_saved
    sl_env3.PGGame.Get_Game_Time = function()
        return 49.0
    end
    load_entry(sl_env3)
    sl_env3.V2_BC_Tick()
    confirm(
        sl_env3.V2_BattleCmd_State.elapsed == 4.0 and sl_env3.V2_BattleCmd_State.last_tick_t == 4.0,
        'post-reload tick advances elapsed to 4.0s (no 45s deployment jump)'
    )
end

local function test_before_sedan_handoff_behaviors_and_live_leak_telemetry()
    local env, ai_p, hum_p, log, objs = make_env()
    local prints = {}
    env.TGWAI = env.TGWAI or {}
    env.TGWAI.Print = function(_, msg)
        prints[#prints + 1] = tostring(msg)
    end
    env.PGServer.Order_Company_With_Target_Object = env.PGServer.Order_Company_With_Target_Object
        or function()
            return true
        end
    env.PGServer.Retreat_Company = env.PGServer.Retreat_Company or function()
        return true
    end
    local alloc_trenches_calls = 0
    local alloc_trenches_n = 0
    env.DefenseManager.AllocateTrenches = function(_, co_list)
        alloc_trenches_calls = alloc_trenches_calls + 1
        alloc_trenches_n = type(co_list) == 'table' and #co_list or 0
    end
    local list_items = {}
    env.DefenseManager.Assets = {
        DefensiveCompanies = {
            Add = function(_, ref, bhv)
                list_items[#list_items + 1] = { gameReference = ref, behaviors = bhv }
            end,
            GetList = function()
                return list_items
            end,
        },
    }
    -- Give AI an ungarrisoned infantry company so fallback run_live_deploy issues a real garrison order.
    local ai_co = {
        id = 610,
        owner = ai_p,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN_00',
        x = 0,
        y = -5000,
        hp = 100,
        states = {},
    }
    objs[#objs + 1] = ai_co
    load_entry(env)
    env.InitializeAI(ai_p)
    local gd = { AIPlayer = ai_p, HumanPlayer = hum_p, OffensiveMode = false, IsNotHistorical = true }
    env.DefenseManager:Init(ai_p, gd)
    env.OffenseManager:Init(ai_p, gd)
    -- Intentionally skip AllocateDefenses so start_tactical_battle_phase runs fallback run_live_deploy.
    log.signals.GamePhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(#log.garrison_orders >= 1, 'fallback deploy in start_tactical_battle_phase garrisoned AI company')
    local saw_start_zero, saw_false_leak = false, false
    for i = 1, #prints do
        if string.find(prints[i], 'V2_BC_STOCK_LEAK_STATUS active=1 wrapped=5/5 total=0', 1, true) then
            saw_start_zero = true
        end
        if string.find(prints[i], 'V2_BC_STOCK_LEAK ', 1, true) then
            saw_false_leak = true
        end
    end
    confirm(saw_start_zero, 'live Entry emits V2_BC_STOCK_LEAK_STATUS active=1 wrapped=5/5 total=0 via on_log')
    confirm(not saw_false_leak, 'fallback run_live_deploy runs inside run_scoped with 0 false leaks')

    -- Unscoped stock order on AI company logs V2_BC_STOCK_LEAK and still forwards to original PGServer.
    local before_moves = #log.move_orders
    env.PGServer.Order_Company_With_Target_Position(ai_co, 'MoveToLocation', 100, -4000)
    confirm(#log.move_orders == before_moves + 1, 'leak counter forwards order without blocking')
    local saw_real_leak = false
    for i = 1, #prints do
        if
            string.find(prints[i], 'V2_BC_STOCK_LEAK api=Order_Company_With_Target_Position unit=610', 1, true)
        then
            saw_real_leak = true
        end
    end
    confirm(saw_real_leak, 'unscoped AI order emits V2_BC_STOCK_LEAK via Entry on_log')

    -- Trigger rollback -> emits pre_rollback status + calls restored DefenseManager:AllocateTrenches.
    env.V2_BestAI_PurchaseTrenches(nil, nil, nil, nil)
    confirm(env.V2_BattleCmd_State.rolled_back == true, 'rollback recorded on bad prebattle args')
    confirm(
        alloc_trenches_calls == 1 and alloc_trenches_n >= 1,
        'F2b handoff calls restored DefenseManager:AllocateTrenches with live companies'
    )
    local saw_pre_rb = false
    for i = 1, #prints do
        if string.find(prints[i], 'V2_BC_STOCK_LEAK_STATUS active=1 wrapped=5/5 total=1', 1, true) then
            saw_pre_rb = true
        end
    end
    confirm(saw_pre_rb, 'rollback emits pre_rollback V2_BC_STOCK_LEAK_STATUS with cumulative total=1')
end

local function setup_entry_with_feature_overrides(overrides, is_offense)
    local env, ai_p, hum_p, log, objs = make_env()
    local orig_req = env.require
    env.require = function(mod_name)
        local mod = orig_req(mod_name)
        if mod_name == 'AI.Commander.V2_BattleCmd_Data' and type(mod) == 'table' then
            mod.FEATURES = mod.FEATURES or {}
            for k, v in pairs(overrides or {}) do
                mod.FEATURES[k] = v
            end
        end
        return mod
    end
    boot_live_commander(env, ai_p, hum_p, is_offense)
    return env, ai_p, hum_p, log, objs
end

local function test_together_live_switches_tank_hold_and_metadata()
    -- 1. V2_BattleCmd_State exposes Prep 22386 feature metadata outside action streams.
    local env, ai_p, _, log, objs = setup_entry_with_feature_overrides({}, true)
    confirm(
        type(env.V2_BattleCmd_State.features) == 'table'
            and type(env.V2_BattleCmd_State.features.names) == 'table'
            and env.V2_BattleCmd_State.features.effective.gap1_combat_orders == true
            and env.V2_BattleCmd_State.features.effective.gap3_dynamic_roster == true,
        'Prep 22386: live V2_BattleCmd_State exports stable per-side feature metadata'
    )

    -- 2. F10b: lone tank awaiting infantry (hold_await_infantry) must NOT spam MoveToLocation every tick.
    strip_ai_companies(objs, ai_p)
    objs[#objs + 1] =
        { id = 260, owner = ai_p, cls = 'Company', ot = 'COMPANY_TANK_GERMAN_M4', x = 0, y = 0, hp = 100 }
    env.V2_BC_PhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    env.V2_BattleCmd_State.attack.phase = 'ASSAULT'
    env.V2_BattleCmd_State.attack.axis_id = 30
    env.V2_BattleCmd_State.attack.axis_x = 0
    env.V2_BattleCmd_State.attack.axis_y = 3000
    load_entry(env)
    local before_m = #log.move_orders
    for _ = 1, 5 do
        env.V2_BC_Tick()
    end
    confirm(
        #log.move_orders == before_m,
        'F10b: step_live_attack_tanks emits 0 MoveToLocation orders while tank holds for infantry'
    )

    -- 3. master_enabled = false disables takeover cleanly at InitializeAI without errors.
    local menv = setup_entry_with_feature_overrides({ master_enabled = false }, false)
    confirm(
        menv.V2_BattleCmd_State and menv.V2_BattleCmd_State.enabled == false,
        'F10: master_enabled=false keeps commander takeover cleanly inactive'
    )

    -- 4. gap3_dynamic_roster = false ignores dynamic ModCompanyData entries (retains stock baseline).
    local genv, g_ai, _, glog = setup_entry_with_feature_overrides({ gap3_dynamic_roster = false }, false)
    g_ai.attrs = { CustomModInfCount = 4 }
    genv.ModCompanyData = {
        {
            Faction = 'Faction2',
            CompanyName = 'COMPANY_CUSTOM_INF_TEST',
            Type = 'INFANTRY',
            CountAttribute = 'CustomModInfCount',
        },
    }
    genv.PGServer.Get_Company_Reinforcement_Limit = function(_, u)
        return u == 'COMPANY_CUSTOM_INF_TEST' and 4 or 0
    end
    genv.DefenseManager:SpawnDefenders(g_ai, 1000)
    local bought_custom = false
    for i = 1, #glog.reinforcements do
        if glog.reinforcements[i].unit == 'COMPANY_CUSTOM_INF_TEST' then
            bought_custom = true
        end
    end
    confirm(not bought_custom, 'Switch: gap3_dynamic_roster=false skips dynamic ModCompanyData units')

    -- 5. gap1_combat_orders = false suppresses Set_Company_Formation/Attack/Retreat_Company baseline.
    local cenv, c_ai, _, clog, cobjs = setup_entry_with_feature_overrides({ gap1_combat_orders = false }, false)
    strip_ai_companies(cobjs, c_ai)
    cobjs[#cobjs + 1] = {
        id = 261,
        owner = c_ai,
        cls = 'Company',
        ot = 'COMPANY_INFANTRY_GERMAN',
        x = 0,
        y = -3000,
        hp = 10,
        max_hp = 100,
    }
    cenv.V2_BC_PhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    cenv.V2_BC_Tick()
    confirm(#clog.retreats == 0, 'Switch: gap1_combat_orders=false skips off-map Retreat_Company')
    confirm(#clog.formations == 0, 'Switch: gap1_combat_orders=false skips Skirmish formation')
    confirm(#clog.target_orders == 0, 'Switch: gap1_combat_orders=false skips Attack target orders')

    -- 6. attack_orders = false also suppresses step_live_attack_tanks orders during ASSAULT.
    local aenv, a_ai, _, alog, aobjs = setup_entry_with_feature_overrides({ attack_orders = false }, true)
    strip_ai_companies(aobjs, a_ai)
    aobjs[#aobjs + 1] =
        { id = 270, owner = a_ai, cls = 'Company', ot = 'COMPANY_TANK_GERMAN_M4', x = 0, y = 0, hp = 100 }
    aobjs[#aobjs + 1] =
        { id = 271, owner = a_ai, cls = 'Company', ot = 'COMPANY_INFANTRY_GERMAN', x = 50, y = 50, hp = 100 }
    aenv.V2_BC_PhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    aenv.V2_BattleCmd_State.attack.phase = 'ASSAULT'
    aenv.V2_BattleCmd_State.attack.axis_id = 30
    aenv.V2_BattleCmd_State.attack.axis_x = 0
    aenv.V2_BattleCmd_State.attack.axis_y = 3000
    load_entry(aenv)
    local am_before, at_before = #alog.move_orders, #alog.target_orders
    aenv.V2_BC_Tick()
    confirm(
        #alog.move_orders == am_before and #alog.target_orders == at_before,
        'Switch: attack_orders=false suppresses live tank move and attack orders'
    )

    -- 7. prebattle_support = false skips run_prebattle_support_plan (0 bombardment queued), and
    --    opening_supply persists across Save/Load hydration.
    local penv, p_ai, _, plog = setup_entry_with_feature_overrides({ prebattle_support = false }, true)
    p_ai.currency = 2400
    p_ai.states = { TECH_MECH_AdvArtillery_1 = true }
    p_ai.attrs = { ArtilleryCompanySiegeCount = 2 }
    penv.PreBattleManager:PurchaseTrenches(p_ai, 2400, {})
    confirm(#plog.prebattle_bombardments == 0, 'Switch: prebattle_support=false skips live prebattle support')
    local senv, s_ai = setup_entry_with_feature_overrides({}, false)
    senv.V2_BC_PhaseStarted({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    s_ai.currency = 1750
    senv.V2_BC_Tick()
    confirm(senv.V2_BattleCmd_State.opening_supply == 1750, 'F9: persist_state saves opening_supply')
    s_ai.currency = 400
    load_entry(senv)
    senv.V2_BC_Tick()
    confirm(senv.V2_BattleCmd_State.opening_supply == 1750, 'F9: hydrate restores opening_supply across reload')
end

test_live_prebattle_deploy_tick_and_saveload()
test_live_fire_support_balloon_tank_and_prebattle()
test_live_acoustic_cb_light_no_tank_and_attack_tank()
test_live_attack_tank_moves_to_enemy_flag()
test_prebattle_rollback_and_gating()
test_historical_tutorial_exclusion_and_delayed_attack_role()
test_p313d_entry_fog_saveload_dead_mirror_and_noncaching_require()
test_team0_neutral_filter_and_fog_snapshot_assertions()
test_attack_role_live_entry_fog_tanks_deploy_and_saveload()
test_takeover_f01_f02_f03_f10_f11_live()
test_f18_hq_fallback_and_ott_wiring()
test_prebattle_build_then_fill_capacity_and_idempotency()
test_prebattle_partial_refusal_and_pop_cap()
test_dynamic_reinforcement_entrance_selection()
test_river_a_neutral_magnets_both_sides()
test_multi_built_plus_retained_works_reserve_and_tanks()
test_p317a_real_engine_sedan_states_and_stormtrooper_voter()
test_p317a_total_refusal_backoff_and_zero_company_safety_net()
test_prebattle_partial_buy_rollback_and_stock_fallback()
test_patch04_static_meta_cache_and_postbattle_timer_stop()
test_review_state_validation_and_entrance_cache()
test_review_transient_refusal_recovery_limit_log_and_floor()
test_gap3_dynamic_mod_and_ott_company_roster()
test_gap1_attack_target_skirmish_and_offmap_retreat()
test_gap04_live_snapshot_trenched_and_enemy_trench_meta()
test_gap7_gap10_gap11_live_entry_real_calling_conventions()
test_pr1310_saveload_clock_and_last_tick_t()
test_before_sedan_handoff_behaviors_and_live_leak_telemetry()
test_together_live_switches_tank_hold_and_metadata()
print('test_battlecmd_entry: OK')
