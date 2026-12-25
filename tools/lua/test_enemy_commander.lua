-- Offline unit and lifecycle tests for Stage 1 Enemy Commander (fair 1.0x, personas,
-- reserve-scaled yield-ground defence, TrackedEnemyWire perception, fortify >= 4 comms,
-- rollback, Save/Reload hygiene, and TEST witness receipts).
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local CommanderData = load(mod_lua .. 'V2/Mechanics/enemy_commanderData.lua', sandbox())
local Commander = load(mod_lua .. 'V2/Mechanics/enemy_commander.lua', sandbox())
local Fortify = load(mod_lua .. 'AI/V2_Strategies/V2_AI_Fortify.lua', sandbox())
local Attack = load(mod_lua .. 'AI/V2_Strategies/V2_AI_Attack.lua', sandbox())
local Defense = load(mod_lua .. 'AI/V2_Strategies/V2_AI_Defense.lua', sandbox())
local Witness = load((dir and (dir .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage1.lua', sandbox())

local function test_personas_and_reducer()
    confirm(Commander.valid_personas(CommanderData))
    local bastion = Commander.get_persona(CommanderData, 'IRON_BASTION')
    local siege = Commander.get_persona(CommanderData, 'SIEGE_BREAKER')
    local opp = Commander.get_persona(CommanderData, 'OPERATIONAL_OPPORTUNIST')
    local elastic = Commander.get_persona(CommanderData, 'ELASTIC_COUNTERPUNCHER')
    confirm(bastion and siege and opp and elastic)
    confirm(bastion.yield_willingness < siege.yield_willingness)
    confirm(siege.yield_willingness < opp.yield_willingness)
    confirm(opp.yield_willingness < elastic.yield_willingness)
    confirm(Commander.comm_trench_target(CommanderData, opp) >= 4)

    -- Deterministic selection avoids immediate repeat.
    local p1 = Commander.select_persona(CommanderData, 1916, nil)
    local p2 = Commander.select_persona(CommanderData, 1916, p1.id)
    confirm(p1.id ~= p2.id)

    -- Reserve scaling: low reserves raise willingness; high reserves lower willingness.
    confirm(Commander.effective_willingness(CommanderData, siege, 1) > siege.yield_willingness)
    confirm(Commander.effective_willingness(CommanderData, siege, 8) < siege.yield_willingness)

    -- Never retreat into nothing when no prepared rear trench exists.
    local no_rear = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 4.0,
        tank_threat = true,
        forward_contested = true,
        has_prepared_rear = false,
        reserves = 1,
        supply = 200,
        yielded = false,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 0,
    })
    confirm(
        no_rear.action == 'HOLD_NO_REAR'
            and no_rear.stop_feeding
            and no_rear.fire_arty
            and not no_rear.allow_bomber
    )

    -- Moderate pressure stops feeding without full retreat.
    local stop_feed = Commander.decide_defense(CommanderData, bastion, {
        losses_per_min = 2.0,
        tank_threat = false,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 4,
        supply = 150,
        yielded = false,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 0,
    })
    confirm(stop_feed.action == 'STOP_FEEDING' and stop_feed.stop_feeding and not stop_feed.allow_bomber)

    -- Heavy pressure with prepared rear yields to next line + shells forward CP.
    local yield_d = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 3.5,
        tank_threat = true,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 1,
        supply = 200,
        yielded = false,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 0,
    })
    confirm(yield_d.action == 'YIELD_TO_NEXT_LINE' and yield_d.fire_arty and not yield_d.allow_bomber)

    -- Low reserves post-yield hold rear killbox (no suicidal retake).
    local hold_rear = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 0,
        tank_threat = false,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 1,
        supply = 200,
        yielded = true,
        arty_ready = true,
        arty_prep_done = true,
        elapsed_since_yield = 20,
    })
    confirm(hold_rear.action == 'HOLD_REAR_KILLBOX' and hold_rear.fire_arty)

    -- Reserves + artillery prep + delay met => COUNTERATTACK.
    local retake = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 0,
        tank_threat = false,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 4,
        supply = 200,
        yielded = true,
        arty_ready = true,
        arty_prep_done = true,
        elapsed_since_yield = 20,
    })
    confirm(retake.action == 'COUNTERATTACK' and not retake.allow_bomber)
end

local function test_attack_perception()
    local wire = { id = 99, owner = 2, x = 150, y = 0 }
    local comp = { id = 10, owner = 1, x = 0, y = 0 }
    local cp1 = { id = 50, cls = 'ScoreTrackCapturePoint' }
    local hq = { id = 1, cls = 'Trench' }
    local game = {
        Is_Object_Valid = function(o)
            return type(o) == 'table' and o.id ~= nil
        end,
        Get_Object_ID = function(o)
            return o.id
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_Classification = function(o)
            return o.cls
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
    }
    local data = {
        AIPlayer = 1,
        MyHQTrench = hq,
        MyControlPoints = { cp1, hq },
        AttackTargets = { Targets = { cp1 } },
        Assets = { TrackedEnemyWire = { wire } },
    }
    local in_w, dist = Attack.in_enemy_wire(game, data, comp, false, 200)
    confirm(in_w and dist == 150)
    confirm(not Attack.in_enemy_wire(game, data, comp, true, 200))
    wire.x = 201
    confirm(not Attack.in_enemy_wire(game, data, comp, false, 200))
    local cps = Attack.collect_control_points(game, data)
    confirm(#cps == 1 and cps[1] == cp1)
    confirm(Attack.is_bomber_mission('COMPANY_AIRCRAFT_GERMAN_BOMBER'))
    confirm(Attack.is_bomber_mission('COMPANY_AIRCRAFT_GERMAN_HARASSMENT'))
    confirm(not Attack.is_bomber_mission('COMPANY_AIRCRAFT_GERMAN_FIGHTER'))

    local atk = Commander.decide_attack(CommanderData, {
        rallied = 1,
        spotted = false,
        free_vision = false,
        wire_dist = 120,
    })
    confirm(not atk.launch_wave and not atk.allow_artillery and atk.in_enemy_wire)
end

local function make_live_env()
    local env = sandbox()
    local orders = { garrisons = {}, attacks = {}, arty = {}, air = {} }
    local receipts = {}
    local timers = {}
    local hq = { id = 1, owner = 1, kind = 'HQ', x = 0, y = 0 }
    local rear = { id = 2, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 400 }
    local fwd = { id = 3, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 1200 }
    local c1 = { id = 11, owner = 1 }
    local c2 = { id = 12, owner = 1 }
    local bat = { id = 21, owner = 1, kind = 'LIGHT_ARTILLERY', busy = false }
    local gd = {
        AIPlayer = 1,
        OffensiveMode = true,
        GamePhase = 'GAME_PHASE_DEPLOYMENT',
        MyHQTrench = hq,
        AllMyArtillery = { bat },
        ObjectsToTrack = { TRENCH_BASIC = 'TRENCH', COMM_TRENCH = 'COMM' },
        Currency_CampaignMinimumSupplement = 100,
        Currency_SpurPurchaseMinimumSupplement = 120,
        Currency_TrenchPurchaseMinimumSupplement = 50,
        Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50,
        Assets = {
            DefensiveTrenches = { fwd, rear },
            DefenseForce = { c1, c2 },
        },
    }
    env.AIData = gd
    env.PGGame = {
        Is_Object_Valid = function(o)
            return type(o) == 'table' and o.id ~= nil
        end,
        Get_Object_ID = function(o)
            return o.id
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_Type_Name = function(o)
            return o.kind
        end,
        Get_Object_Classification = function()
            return 'Trench'
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Player_Currency = function()
            return 500
        end,
        Get_Object_Attribute_Value = function(_, attr)
            return attr == 'InfantryCompanyCount' and 5 or 0
        end,
        Is_Object_In_State = function(o, st)
            return st == 'BarrageInProgress' and o.busy == true
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Get_Companies_Occupying_Trench = function(tr, set)
            if tr == fwd then
                set[1] = c1
            elseif tr == rear then
                set[1] = c1
                set[2] = c2
            end
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
    }
    env.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return 1
        end,
        Order_Company_Garrison_Trench = function(c, tr)
            orders.garrisons[#orders.garrisons + 1] = { c = c.id, tr = tr.id }
        end,
        Order_Company_With_Target_Position = function(c, kind, x, y)
            orders.attacks[#orders.attacks + 1] = { c = c.id, kind = kind, x = x, y = y }
        end,
        Can_Ability_Target_Position = function()
            return true
        end,
        Use_Ability_Item_With_Target_Position = function(b, ability, x, y)
            orders.arty[#orders.arty + 1] = { b = b.id, ability = ability, x = x, y = y }
            return true
        end,
    }
    env.Misc = {
        IsObjectValid = function(o)
            return type(o) == 'table'
        end,
        GetObjectsInRadius = function()
            return { rear }
        end,
    }
    env.Timer = {
        Create = function(_, name)
            local t = { name = name, starts = 0 }
            function t:Start(rep, cadence, fn)
                self.rep = rep
                self.cadence = cadence
                self.fn = fn
                self.starts = self.starts + 1
            end
            timers[#timers + 1] = t
            return t
        end,
    }
    env.InitializeAI = function() end
    env.LoadGameplayData = function(_)
        gd.Currency_CampaignMinimumSupplement = 100
        gd.Currency_SpurPurchaseMinimumSupplement = 120
        gd.Currency_TrenchPurchaseMinimumSupplement = 50
        gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50
    end
    local next_id = 100
    env.PreBattleManager = {
        Supplement = function(_, _, _)
            return 50
        end,
        GetBaseObjectType = function(_, asset)
            return asset
        end,
        FindExistingObject = function(_, _)
            return nil
        end,
        SpawnAsset = function(_, _, asset)
            next_id = next_id + 1
            local obj =
                { id = next_id, owner = 1, kind = asset.ObjectType, x = asset.Position.X, y = asset.Position.Y }
            gd.Assets.DefensiveTrenches[#gd.Assets.DefensiveTrenches + 1] = obj
            return obj
        end,
        Purchase = function(_, _, rem)
            return rem - 20
        end,
        PurchaseTrenches = function(_, _, _, _)
            return 100
        end,
    }
    env.OffenseManager = {
        Init = function(_, _, _)
            return true
        end,
    }
    env.DefenseManager = {
        GamePhaseStarted = false,
        AllocateDefenses = function(_, _)
            return true
        end,
    }
    env.AbilityManager = {
        LaunchAirMission = function(_, _, mission)
            orders.air[#orders.air + 1] = mission
            return true
        end,
    }
    local mods = {
        ['AI.TGWAI'] = true,
        ['V2.Mechanics.enemy_commanderData'] = CommanderData,
        ['V2.Mechanics.enemy_commander'] = Commander,
        ['AI.V2_Strategies.V2_AI_Fortify'] = Fortify,
        ['AI.V2_Strategies.V2_AI_Attack'] = Attack,
        ['AI.V2_Strategies.V2_AI_Defense'] = Defense,
        ['AI.V2_TESTAiStage1'] = Witness,
    }
    env.require = function(name)
        if mods[name] ~= nil then
            return mods[name]
        end
        if string.sub(name, 1, 11) == 'AI.V2_TEST_' then
            receipts[#receipts + 1] = name
            return true
        end
        error('unexpected require: ' .. tostring(name))
    end
    return env, orders, receipts, timers, { hq = hq, rear = rear, fwd = fwd, c1 = c1, gd = gd }
end

local function assert_plain_table(tbl)
    confirm(type(tbl) == 'table')
    for k, v in pairs(tbl) do
        local kt, vt = type(k), type(v)
        confirm(kt == 'string' or kt == 'number')
        confirm(vt == 'string' or vt == 'number' or vt == 'boolean')
    end
end

local function test_full_lifecycle_and_saveload()
    local env, orders, receipts, timers, objs = make_live_env()
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    if dir then
        confirm(#receipts == 1 and receipts[1] == 'AI.V2_TEST_delegate_ok')
    else
        confirm(env.V2_BestAI_AttachWitness(Witness.create(env.require)))
    end

    -- LoadGameplayData zeroes all 4 free Supply supplements.
    env.LoadGameplayData('AI.data.DefaultData')
    confirm(Fortify.supplements_zero(objs.gd))
    confirm(env.PreBattleManager:Supplement(0, 100) == 0)

    -- Pre-battle fortification builds >= 5 comm trenches (ELASTIC target) even when stock built 0.
    local layout = {}
    for i = 1, 6 do
        layout[i] = { ObjectType = 'COMM_TRENCH', Position = { X = i * 50, Y = 500 } }
    end
    local spent = env.PreBattleManager:PurchaseTrenches(1, 500, layout)
    confirm(spent == 200)

    -- OffenseManager.Init activates V2 in defend mode (forced by Stage 1 witness).
    env.OffenseManager:Init(1, objs.gd)
    confirm(objs.gd.OffensiveMode == false)
    confirm(#timers == 1 and timers[1].starts == 1)

    -- Defensive bomber is blocked; fighter CAP passes through.
    confirm(env.AbilityManager:LaunchAirMission({ x = 0, y = 0 }, 'COMPANY_AIRCRAFT_GERMAN_BOMBER') == nil)
    confirm(env.AbilityManager:LaunchAirMission({ x = 0, y = 0 }, 'COMPANY_AIRCRAFT_GERMAN_FIGHTER') == true)
    confirm(#orders.air == 1)

    -- Live battle ticks drive deterministic yield_fallback -> def_arty -> counterattack.
    objs.gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    env.V2_BestAI_DefenseTick()
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 1 and orders.garrisons[1].tr == objs.rear.id)
    confirm(#orders.arty == 1)

    -- Stock re-feed into the yielded forward trench is blocked while yielded!
    env.PGServer.Order_Company_Garrison_Trench(objs.c1, objs.fwd)
    confirm(#orders.garrisons == 1)

    -- Two ticks later: counterattack executes.
    env.V2_BestAI_DefenseTick()
    env.V2_BestAI_DefenseTick()
    confirm(#orders.attacks == 2)

    -- Save/Load hygiene: _G.V2_BestAIState is strictly plain data; rehydrate creates 0 duplicate timers.
    assert_plain_table(env.V2_BestAIState)
    confirm(env.V2_BestAI_Rehydrate() == true)
    confirm(#timers == 1 and timers[1].starts == 1)

    -- Exact paired receipts emitted in order.
    local expected = {
        'AI.V2_TEST_delegate_ok',
        'AI.V2_TEST_fortify_elastic',
        'AI.V2_TEST_defend_elastic',
        'AI.V2_TEST_yield_fallback',
        'AI.V2_TEST_def_arty',
        'AI.V2_TEST_counterattack',
    }
    confirm(#receipts == #expected)
    for i = 1, #expected do
        confirm(receipts[i] == expected[i])
    end

    -- Rollback restores every original stock callback cleanly.
    env.V2_BestAI_Rollback()
    confirm(env.PreBattleManager:Supplement(0, 100) == 50)
end

test_personas_and_reducer()
test_attack_perception()
test_full_lifecycle_and_saveload()
print('test_enemy_commander: PASS')
