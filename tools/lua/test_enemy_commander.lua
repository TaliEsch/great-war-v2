-- Offline unit, lifecycle, failure/rollback, and stock-TGWAI replay tests for Stage 1 Enemy Commander.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local Mocks = dofile('tools/lua/engine_mocks.lua')
local dir, source = arg[1], arg[2]
local load, sandbox = host_fixture(source)
local mod_lua = dir or 'mod/Data/luaversions/current/lua/'

local Core = load(mod_lua .. 'V2/Core.lua', sandbox())
local Store = load(mod_lua .. 'V2/Store.lua', sandbox())
local Util = load(mod_lua .. 'V2/Util.lua', sandbox())
local CommanderData = load(mod_lua .. 'V2/Mechanics/enemy_commanderData.lua', sandbox())
local Commander = load(mod_lua .. 'V2/Mechanics/enemy_commander.lua', sandbox())
local Fortify = load(mod_lua .. 'AI/V2_Strategies/V2_AI_Fortify.lua', sandbox())
local Defense = load(mod_lua .. 'AI/V2_Strategies/V2_AI_Defense.lua', sandbox())
local Witness = load((dir and (dir .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage1.lua', sandbox())

local function test_personas()
    confirm(Commander.id == 'enemy_commander' and Commander.version == 1)
    confirm(Commander.events.ai_select and Commander.events.ai_defense and Commander.events.ai_arty_fired)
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

    local p1 = Commander.select_persona(CommanderData, 1916, nil)
    local p2 = Commander.select_persona(CommanderData, 1916, p1.id)
    confirm(p1.id ~= p2.id)
    confirm(Commander.effective_willingness(CommanderData, siege, 1) > siege.yield_willingness)
    confirm(Commander.effective_willingness(CommanderData, siege, 8) < siege.yield_willingness)
end

local function test_defense_reducer()
    local bastion = Commander.get_persona(CommanderData, 'IRON_BASTION')
    local elastic = Commander.get_persona(CommanderData, 'ELASTIC_COUNTERPUNCHER')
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

local function test_store_validation()
    -- Store validation rejects invalid state and preserves valid state across reload.
    confirm(not Commander.valid({ persona_id = 'UNKNOWN' }, CommanderData, 0, Util))
    confirm(not Commander.valid({ allow_bomber = true }, CommanderData, 0, Util))
    confirm(not Commander.valid({}, CommanderData, 1, Util))
    local nop = function() end
    local rt = {
        config = {
            schema = 3,
            log_prefix = 'test ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 1,
            max_round = 10,
        },
        core = Core,
        store = Store,
        util = Util,
        log = { result = nop, candidate = nop, ignored = nop, event = nop },
        modules = { { rule = Commander, data = CommanderData } },
    }
    local root = Store.start(rt, 0, nil, false)
    Core.dispatch(rt, root, { kind = 'ai_select', round = 0, payload = { forced_persona = 'SIEGE_BREAKER' } })
    confirm(root.slots.enemy_commander.data.persona_id == 'SIEGE_BREAKER')
    -- Repeat ai_select stays locked unless reselect = true is passed explicitly.
    Core.dispatch(rt, root, { kind = 'ai_select', round = 0, payload = { seed = 1916 } })
    confirm(root.slots.enemy_commander.data.persona_id == 'SIEGE_BREAKER')
    Core.dispatch(rt, root, { kind = 'ai_select', round = 0, payload = { seed = 1916, reselect = true } })
    local rotated = root.slots.enemy_commander.data.persona_id
    confirm(rotated ~= 'SIEGE_BREAKER')
    -- ai_arty_fired only sets arty_prep_done while yielded == true.
    Core.dispatch(rt, root, { kind = 'ai_arty_fired', round = 0 })
    confirm(root.slots.enemy_commander.data.arty_prep_done == false)
    local reloaded = Store.start(rt, 0, Util.copy(root), true)
    confirm(reloaded.slots.enemy_commander.data.persona_id == rotated)
end

local function make_game_double(extra)
    local game = {
        Is_Object_Valid = function(o)
            return type(o) == 'table' and o.id ~= nil and o.destroyed ~= true
        end,
        Get_Object_ID = function(o)
            assert(
                type(o) == 'table' and o.id ~= nil and o.destroyed ~= true,
                'Get_Object_ID on invalid handle'
            )
            return o.id
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_Type_Name = function(o)
            return o.kind
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Is_Object_In_State = function(o, st)
            if st == 'BarrageInProgress' then
                return o.busy == true
            end
            if st == 'IsInBrush' then
                return o.in_brush == true
            end
            return false
        end,
    }
    for k, v in pairs(extra or {}) do
        game[k] = v
    end
    return game
end

local function test_live_threat_and_artillery_guards()
    local fwd = { id = 3, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 1200 }
    local rear = { id = 2, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 400 }
    local tank_unspotted = { id = 89, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 2000 }
    local tank_dead =
        { id = 88, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 1600, destroyed = true }
    local tank_enemy_fog = { id = 87, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 500, y = 1600 }
    local anti_tank = { id = 86, owner = 2, kind = 'COMPANY_ANTITANK_TEAM', x = 100, y = 5200 }
    local tank_brush =
        { id = 90, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 1800, in_brush = true }
    local tank_fog = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 500, y = 1800 }
    local tank_far = { id = 93, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 6000 }
    local tank_seen = { id = 92, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 1800 }
    local cp_neutral = { id = 70, owner = 99 }
    local heavy_trench = { id = 22, owner = 1, kind = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00', busy = false }
    local heavy_co = { id = 220, owner = 1, kind = 'COMPANY_ARTY_GERMAN_HOWITZER_00', busy = false }
    local ai_co = { id = 11, owner = 1 }
    local human_co = { id = 19, owner = 2 }
    local game = make_game_double({
        Get_Company_From_Object = function(o)
            if o == heavy_trench then
                return heavy_co
            end
            return nil
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Get_Companies_Occupying_Trench = function(_, set)
            set[1] = ai_co
            set[2] = human_co
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
    })
    local can_see_x = 100
    local server = {
        Can_See_Position = function(_, x, _)
            return x == can_see_x
        end,
        Order_Company_Garrison_Trench = function(c, _)
            confirm(c == ai_co)
        end,
        Order_Company_With_Target_Position = function(c, _, _, _)
            confirm(c == ai_co)
        end,
    }
    local data = {
        AIPlayer = 1,
        HumanPlayer = 2,
        MyControlPoints = { cp_neutral },
        AllMyArtillery = { heavy_trench },
        ObjectsToTrack = {
            COMPANY_TANK_BRITISH_M4 = 'TANK',
            COMPANY_ANTITANK_TEAM = 'INFANTRY',
            COMPANY_ARTY_GERMAN_HOWITZER_00 = 'ARTILLERY_HEAVY',
            TRENCH_ARTILLERY_COMPANY_GERMAN_00 = 'TRENCH_ARTILLERY_HEAVY',
        },
        -- Omniscient EnemyForces must NOT leak through Fog of War or crash on destroyed handles.
        EnemyForces = {
            GetObjects = function()
                return { tank_unspotted, tank_dead, tank_enemy_fog, anti_tank }
            end,
        },
        SpottedEnemyCompanies = {
            [tank_unspotted] = false,
            [tank_dead] = true,
            [tank_brush] = true,
            [tank_fog] = true,
            [tank_far] = true,
        },
    }
    local ctx = { game = game, server = server, data = data }
    -- Unspotted, brush, fog, far-across-map tank (d=4800), and non-human CP must NOT trigger threat/contest.
    local has_tank0, contested0 = Defense.observe_threat(ctx, fwd)
    confirm(not has_tank0 and not contested0)

    -- Only a spotted, non-brush, visible enemy within assault proximity triggers threat/contest.
    data.SpottedEnemyCompanies[tank_seen] = true
    local has_tank, contested = Defense.observe_threat(ctx, fwd)
    confirm(has_tank and contested)

    -- Mixed-occupancy contested trench orders ONLY AI companies, never human companies.
    confirm(Defense.withdraw_to_rear(ctx, fwd, rear) == 1)
    confirm(Defense.launch_counterattack(ctx, fwd, nil, nil, rear) == 1)

    -- Destroyed yielded trench falls back cleanly to saved yield coordinates.
    local dead_fwd = { id = 3, destroyed = true }
    local game_dead = make_game_double({
        Get_Object_By_ID = function()
            return dead_fwd
        end,
    })
    local resolved_obj, rx, ry = Defense.resolve_yielded_target(game_dead, 3, 25, 1200)
    confirm(resolved_obj == nil and rx == 25 and ry == 1200)

    -- Heavy emplacement unwraps to its artillery company and uses uppercase stock ability name.
    local bat, ability = Defense.find_ready_artillery(game, data)
    confirm(bat == heavy_co and ability == 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM')

    -- Multi-battery fallback: untargetable heavy battery falls through to ready light battery.
    local light_trench = { id = 23, owner = 1, kind = 'TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00', busy = false }
    local light_co = { id = 230, owner = 1, kind = 'COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00', busy = false }
    local game_multi = make_game_double({
        Get_Company_From_Object = function(o)
            if o == heavy_trench then
                return heavy_co
            end
            if o == light_trench then
                return light_co
            end
            return nil
        end,
        Get_Company_Health = function(o)
            return o.hp or 0
        end,
    })
    local data_multi = {
        AIPlayer = 1,
        HumanPlayer = 2,
        MyControlPoints = { { id = 71, owner = 2 } },
        AllMyArtillery = { heavy_trench, light_trench },
        ObjectsToTrack = {
            COMPANY_ARTY_GERMAN_HOWITZER_00 = 'ARTILLERY_HEAVY',
            COMPANY_ARTY_GERMAN_LIGHT_FIELD_GUN_00 = 'ARTILLERY_LIGHT',
        },
        SpottedEnemyCompanies = {},
        Assets = {
            DefensiveCompanies = {
                GetObjects = function()
                    return { { id = 11, owner = 1, hp = 80 }, { id = 12, owner = 1, hp = 60 } }
                end,
            },
        },
    }
    -- Human-owned CP in MyControlPoints marks front contested; read_company_health_map records hp >= 0.
    local _, cp_contested =
        Defense.observe_threat({ game = game_multi, server = server, data = data_multi }, fwd)
    confirm(cp_contested)
    local fc, fhp, hp_map = Defense.read_company_health_map(game_multi, data_multi)
    confirm(fc == 2 and fhp == 140 and hp_map[11] == 80 and hp_map[12] == 60)
    -- Lethal 0-HP drop and normalized 0..1 HP drop scale cleanly by peak HP.
    confirm(Defense.compute_present_hp_loss({ [11] = 80, [12] = 60 }, { [11] = 0, [12] = 60 }) > 2.9)
    local norm_loss = Defense.compute_present_hp_loss({ [11] = 1.0 }, { [11] = 0.7 }, { [11] = 1.0 })
    confirm(norm_loss > 0.85 and norm_loss < 0.95)

    -- Friendly-fire clearance: enemy in melee (<350) at occupied trench must NOT draw artillery onto own garrison.
    local melee_enemy = { id = 95, owner = 2, kind = 'COMPANY_INF_BRITISH', x = 50, y = 1350 }
    local game_ff = make_game_double({
        Get_Company_From_Object = function(o)
            return o == light_trench and light_co or nil
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Get_Companies_Occupying_Trench = function(tr, set)
            if tr == fwd then
                set[1] = { id = 11, owner = 1, x = 0, y = 1200 }
            end
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
    })
    local ff_data = {
        AIPlayer = 1,
        HumanPlayer = 2,
        AllMyArtillery = { light_trench },
        ObjectsToTrack = data_multi.ObjectsToTrack,
        SpottedEnemyCompanies = { [melee_enemy] = true },
        Assets = {
            DefensiveCompanies = {
                GetObjects = function()
                    return {}
                end,
            },
        },
    }
    local ff_target_y
    local ff_ctx = {
        game = game_ff,
        data = ff_data,
        server = {
            Can_See_Position = function()
                return true
            end,
            Can_Ability_Target_Position = function()
                return true
            end,
            Use_Ability_Item_With_Target_Position = function(_, _, _, ty)
                ff_target_y = ty
                return true
            end,
        },
    }
    confirm(not Defense.fire_defensive_artillery(ff_ctx, fwd))
    local clear_enemy = { id = 96, owner = 2, kind = 'COMPANY_INF_BRITISH', x = 50, y = 1800 }
    ff_data.SpottedEnemyCompanies[clear_enemy] = true
    confirm(Defense.fire_defensive_artillery(ff_ctx, fwd) and ff_target_y == clear_enemy.y)

    -- Fallback aim onto unoccupied trench is still blocked when an OwnedForces company is within 350.
    local empty_fwd = { id = 4, owner = 2, kind = 'TRENCH_BASIC', x = 0, y = 1200 }
    ff_data.SpottedEnemyCompanies = {}
    ff_data.OwnedForces = {
        GetObjects = function()
            return { { id = 55, owner = 1, x = 100, y = 1200 } }
        end,
    }
    confirm(not Defense.fire_defensive_artillery(ff_ctx, empty_fwd))
    local fired_b, fired_ab
    local ok_fallback = Defense.fire_defensive_artillery({
        game = game_multi,
        data = data_multi,
        server = {
            Can_Ability_Target_Position = function(b, ab)
                return b == light_co and ab == 'UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM'
            end,
            Use_Ability_Item_With_Target_Position = function(b, ab)
                fired_b, fired_ab = b, ab
                return true
            end,
        },
    }, fwd)
    confirm(
        ok_fallback
            and fired_b == light_co
            and fired_ab == 'UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM'
    )

    -- Fail closed on Can_Ability_Target_Position nil/error and Use_Ability false.
    local function arty_ctx(can_fn, use_fn)
        return {
            game = game,
            data = data,
            server = {
                Can_Ability_Target_Position = can_fn,
                Use_Ability_Item_With_Target_Position = use_fn,
            },
        }
    end
    local ret_true = function()
        return true
    end
    confirm(not Defense.fire_defensive_artillery(
        arty_ctx(function()
            return nil
        end, ret_true),
        fwd
    ))
    confirm(not Defense.fire_defensive_artillery(
        arty_ctx(function()
            error('can_err')
        end, ret_true),
        fwd
    ))
    confirm(not Defense.fire_defensive_artillery(
        arty_ctx(ret_true, function()
            return false
        end),
        fwd
    ))
    confirm(Defense.is_bomber_mission('COMPANY_AIRCRAFT_GERMAN_BOMBER'))
    confirm(not Defense.is_bomber_mission('COMPANY_AIRCRAFT_GERMAN_FIGHTER'))
end

local function make_live_env(opts)
    local cfg = opts or {}
    local env = sandbox()
    local orders = { garrisons = {}, attacks = {}, arty = {}, air = {}, dangerous = {}, alloc = {}, logs = {} }
    local receipts = {}
    local timers = {}
    local hq = { id = 1, owner = 1, kind = 'HQ', x = 0, y = 0 }
    local rear = nil
    if not cfg.no_rear then
        rear = { id = 2, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 400 }
    end
    local fwd = { id = 3, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 1200 }
    local c1 = { id = 11, owner = 1, hp = 100 }
    local c2 = { id = 12, owner = 1, hp = 100 }
    local def_companies = { c1, c2 }
    local bat = { id = 21, owner = 1, kind = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00', busy = false }
    local bat_co = { id = 210, owner = 1, kind = 'COMPANY_ARTY_GERMAN_HOWITZER_00', busy = false }
    local trenches = rear and { fwd, rear } or { fwd }
    local by_id = { [hq.id] = hq, [fwd.id] = fwd, [c1.id] = c1, [c2.id] = c2 }
    if rear then
        by_id[rear.id] = rear
    end
    local spotted = {}
    local signals = {}
    local pool = { infantry = 8 }
    local gd = {
        AIPlayer = 1,
        HumanPlayer = 2,
        OffensiveMode = true,
        GamePhase = 'GAME_PHASE_DEPLOYMENT',
        MyHQTrench = hq,
        MyControlPoints = { { id = 77, owner = 99 } },
        AllMyArtillery = { bat },
        ObjectsToTrack = {
            TRENCH_BASIC = 'TRENCH',
            COMM_TRENCH = 'COMM',
            COMPANY_TANK_BRITISH_M4 = 'TANK',
            COMPANY_ARTY_GERMAN_HOWITZER_00 = 'ARTILLERY_HEAVY',
            TRENCH_ARTILLERY_COMPANY_GERMAN_00 = 'TRENCH_ARTILLERY_HEAVY',
        },
        Currency_CampaignMinimumSupplement = 100,
        Currency_SpurPurchaseMinimumSupplement = 120,
        Currency_TrenchPurchaseMinimumSupplement = 50,
        Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50,
        SpottedEnemyCompanies = spotted,
        Assets = {
            DefensiveTrenches = trenches,
            DefensiveCompanies = {
                GetObjects = function()
                    return def_companies
                end,
                Count = function()
                    return #def_companies
                end,
            },
        },
    }
    env.AIData = gd
    env.PGGame = make_game_double({
        Get_Object_By_ID = function(id)
            return by_id[id]
        end,
        Get_Company_From_Object = function(o)
            if o == bat then
                return bat_co
            end
            return nil
        end,
        Get_Company_Health = function(o)
            return o.hp or 100
        end,
        Get_Object_Classification = function(o)
            return o and o.class or 'Building'
        end,
        Get_Player_Currency = function()
            return 500
        end,
        Get_Object_Attribute_Value = function(_, attr)
            return attr == 'InfantryCompanyCount' and pool.infantry or 0
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Get_Companies_Occupying_Trench = function(tr, set)
            if tr == fwd and fwd.owner == 1 then
                set[1] = c1
            elseif tr == rear and rear ~= nil then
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
        Get_Trench_Occupied_By_Company = function(c)
            return (c == c1 or c == c2) and rear or nil
        end,
        Create_Timer = function()
            local t = { active = false, starts = 0, stops = 0 }
            timers[#timers + 1] = t
            return t
        end,
        Start_Timer = function(t, rep, cadence, fn)
            t.active = true
            t.rep = rep
            t.cadence = cadence
            t.fn = fn
            t.starts = t.starts + 1
        end,
        Is_Timer_Active = function(t)
            return t and t.active == true
        end,
        Stop_Timer = function(t)
            if t then
                t.active = false
                t.stops = t.stops + 1
            end
        end,
        Register_Object_Signal = function(obj, sig, fn, user_data)
            local h = { obj = obj, sig = sig, fn = fn, user_data = user_data, active = true }
            signals[#signals + 1] = h
            return h
        end,
        Unregister_Object_Signal = function(h)
            if type(h) == 'table' then
                h.active = false
            end
        end,
    })
    env.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return 1
        end,
        Can_See_Position = function()
            return true
        end,
        Console_Log = function(msg)
            orders.logs[#orders.logs + 1] = msg
        end,
        Order_Company_Garrison_Trench = function(c, tr)
            orders.garrisons[#orders.garrisons + 1] = { c = c.id, tr = tr.id }
        end,
        Order_Company_Ungarrison = function(c)
            orders.ungarrisons = orders.ungarrisons or {}
            orders.ungarrisons[#orders.ungarrisons + 1] = c.id
            return true
        end,
        Order_Company_With_Target_Position = function(c, kind, x, y)
            orders.attacks[#orders.attacks + 1] = { c = c.id, kind = kind, x = x, y = y }
        end,
        Can_Ability_Target_Position = function(b, ability)
            return b == bat_co and ability == 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM'
        end,
        Use_Ability_Item_With_Target_Position = function(b, ability, x, y)
            if cfg.arty_refuse or b ~= bat_co then
                return false
            end
            orders.arty[#orders.arty + 1] = { b = b.id, ability = ability, x = x, y = y }
            return true
        end,
    }
    env.Misc = {
        IsObjectValid = function(o)
            return type(o) == 'table'
        end,
        GetObjectsInRadius = function()
            return rear and { rear } or { fwd }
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
    local built_by_x = {}
    env.PreBattleManager = {
        Supplement = function(_, _, _)
            return 50
        end,
        GetBaseObjectType = function(_, asset)
            return asset
        end,
        FindExistingObject = function(_, asset)
            return built_by_x[asset.Position.X]
        end,
        SpawnAsset = function(_, _, asset, persisted)
            confirm(persisted == false)
            next_id = next_id + 1
            local obj =
                { id = next_id, owner = 1, kind = asset.ObjectType, x = asset.Position.X, y = asset.Position.Y }
            built_by_x[asset.Position.X] = obj
            return obj, nil, 5
        end,
        Purchase = function(_, _, rem, reimb)
            confirm(reimb == 5)
            return rem - 20 + reimb
        end,
        PurchaseTrenches = function(_, _, _, _)
            if cfg.fortify_fail then
                error('spawn_boom')
            end
            return 100
        end,
    }
    env.OffenseManager = {
        Init = function(_, _, _)
            return true
        end,
        ScoutCheck = function()
            orders.scouts = (orders.scouts or 0) + 1
            return true
        end,
    }
    env.DefenseManager = {
        GamePhaseStarted = false,
        TrenchManager = {
            SetTrenchDangerous = function(_, tr, level)
                orders.dangerous[#orders.dangerous + 1] = { tr = tr.id, level = level }
            end,
        },
        AllocateDefenses = function(_, list)
            orders.alloc[#orders.alloc + 1] = list
            return true
        end,
        AllocateTrenches = function(_, _, list, _)
            orders.alloc[#orders.alloc + 1] = list
            return true
        end,
    }
    env.AbilityManager = {
        LaunchAirMission = function(_, _, mission)
            orders.air[#orders.air + 1] = mission
            return true
        end,
    }
    local env_witness = load((dir and (dir .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage1.lua', env)
    local mods = {
        ['AI.TGWAI'] = true,
        ['V2.Core'] = Core,
        ['V2.Store'] = Store,
        ['V2.Util'] = Util,
        ['V2.Mechanics.enemy_commanderData'] = CommanderData,
        ['V2.Mechanics.enemy_commander'] = Commander,
        ['AI.V2_Strategies.V2_AI_Fortify'] = Fortify,
        ['AI.V2_Strategies.V2_AI_Defense'] = Defense,
        ['AI.V2_TESTAiStage1'] = env_witness,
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
    return env,
        orders,
        receipts,
        timers,
        {
            hq = hq,
            rear = rear,
            fwd = fwd,
            c1 = c1,
            c2 = c2,
            def_companies = def_companies,
            by_id = by_id,
            signals = signals,
            bat_co = bat_co,
            gd = gd,
            spotted = spotted,
            pool = pool,
        }
end

local function assert_receipts(receipts, expected)
    confirm(#receipts == #expected)
    for i = 1, #expected do
        confirm(receipts[i] == expected[i])
    end
end

local function run_post_yield_retake(env, orders, objs, tank)
    -- Enemy captures yielded forward trench; post-yield ticks must target enemy/fwd, never rear.
    objs.fwd.owner = 2

    -- Tick 4: spotted enemy tank still present => HOLD_REAR_KILLBOX shells assaulting tank.
    env.V2_BestAI_DefenseTick()
    confirm(#orders.attacks == 0)
    confirm(#orders.arty == 2 and orders.arty[2].y == tank.y)

    -- Tick 5: enemy tank gone, delay met + arty_prep_done => COUNTERATTACK onto captured fwd, reset prep.
    objs.spotted[tank] = nil
    env.V2_BestAI_DefenseTick()
    confirm(#orders.attacks == 2 and orders.attacks[1].y == objs.fwd.y and orders.attacks[2].y == objs.fwd.y)
    confirm(orders.attacks[1].kind == 'MoveToLocation' and orders.attacks[2].kind == 'MoveToLocation')
    confirm(orders.ungarrisons and #orders.ungarrisons == 2)
    confirm(#orders.arty == 3 and orders.arty[3].y == objs.fwd.y)
    confirm(#orders.dangerous == 2 and orders.dangerous[2].tr == objs.fwd.id and orders.dangerous[2].level == 0)
    local st_after = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st_after.yielded == false and st_after.arty_prep_done == false)
end

local function run_live_defense_sequence(env, orders, objs)
    objs.gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    -- Ticks 1-2: parked distant tank (d=4800) + off-map pool drop (8->5) must HOLD quietly at pressure=0.
    local far_tank = { id = 90, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 6000 }
    objs.spotted[far_tank] = true
    env.V2_BestAI_DefenseTick()
    objs.pool.infantry = 5
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 0 and #orders.arty == 0)
    confirm(#orders.logs == 2)
    objs.spotted[far_tank] = nil

    -- Tick 3: real spotted enemy tank advances within assault range => yield + heavy arty on assaulting tank.
    local tank = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 1800 }
    objs.spotted[tank] = true
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 1 and orders.garrisons[1].tr == objs.rear.id)
    confirm(
        #orders.dangerous == 1 and orders.dangerous[1].tr == objs.fwd.id and orders.dangerous[1].level == -1
    )
    confirm(
        #orders.arty == 1
            and orders.arty[1].b == objs.bat_co.id
            and orders.arty[1].y == tank.y
            and orders.arty[1].ability == 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM'
    )
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.arty_prep_done == true)

    env.DefenseManager:AllocateDefenses({ objs.fwd, objs.rear })
    confirm(#orders.alloc[1] == 1 and orders.alloc[1][1] == objs.rear)
    env.DefenseManager:AllocateTrenches({}, { objs.fwd, objs.rear }, false)
    confirm(#orders.alloc[2] == 1 and orders.alloc[2][1] == objs.rear)

    run_post_yield_retake(env, orders, objs, tank)
end

local function test_full_lifecycle()
    local env, orders, receipts, timers, objs = make_live_env()
    local orig_garrison = env.PGServer.Order_Company_Garrison_Trench
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    confirm(env.PGServer.Order_Company_Garrison_Trench == orig_garrison)
    if dir then
        assert_receipts(receipts, { 'AI.V2_TEST_delegate_ok' })
    else
        confirm(env.V2_BestAI_AttachWitness(Witness.create(env.require, env.PGServer)))
    end

    env.LoadGameplayData('AI.data.DefaultData')
    confirm(Fortify.supplements_zero(objs.gd))
    confirm(env.PreBattleManager:Supplement(0, 100) == 0)

    local layout = {}
    for i = 1, 6 do
        layout[i] = { ObjectType = 'COMM_TRENCH', Position = { X = i * 50, Y = 500 } }
    end
    confirm(env.PreBattleManager:PurchaseTrenches(1, 500, layout) == 175)

    env.OffenseManager:Init(1, objs.gd)
    confirm(objs.gd.OffensiveMode == false)
    confirm(#timers == 1 and timers[1].active and timers[1].starts == 1)

    confirm(env.AbilityManager:LaunchAirMission({ x = 0, y = 0 }, 'COMPANY_AIRCRAFT_GERMAN_BOMBER') == nil)
    confirm(env.AbilityManager:LaunchAirMission({ x = 0, y = 0 }, 'COMPANY_AIRCRAFT_GERMAN_FIGHTER') == true)
    confirm(#orders.air == 1)

    run_live_defense_sequence(env, orders, objs)

    local root = env.V2_BestAI_StoreRoot()
    confirm(type(root) == 'table' and root.slots.enemy_commander.data.persona_id == 'ELASTIC_COUNTERPUNCHER')
    assert_receipts(receipts, {
        'AI.V2_TEST_delegate_ok',
        'AI.V2_TEST_fortify_elastic',
        'AI.V2_TEST_defend_elastic',
        'AI.V2_TEST_hold_quiet',
        'AI.V2_TEST_hp_raw',
        'AI.V2_TEST_yield_fallback',
        'AI.V2_TEST_def_arty',
        'AI.V2_TEST_read_p60',
        'AI.V2_TEST_read_r_mid',
        'AI.V2_TEST_read_l0',
        'AI.V2_TEST_act_yield',
        'AI.V2_TEST_trigger_tank',
        'AI.V2_TEST_trigger_contest',
        'AI.V2_TEST_hold_killbox',
        'AI.V2_TEST_act_killbox',
        'AI.V2_TEST_counterattack',
        'AI.V2_TEST_read_p00',
        'AI.V2_TEST_act_retake',
    })

    env.V2_BestAI_Rollback()
    confirm(not timers[1].active and timers[1].stops == 1)
    confirm(env.PreBattleManager:Supplement(0, 100) == 50)
end

local function test_failure_and_rollback_branches()
    -- Artillery refusal must NOT emit def_arty or trigger counterattack.
    local env1, orders1, receipts1, _, objs1 = make_live_env({ arty_refuse = true })
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env1)
    if not dir then
        env1.V2_BestAI_AttachWitness(Witness.create(env1.require))
    end
    env1.LoadGameplayData('AI.data.DefaultData')
    env1.OffenseManager:Init(1, objs1.gd)
    objs1.gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    local tank1 = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 1800 }
    objs1.spotted[tank1] = true
    for _ = 1, 3 do
        env1.V2_BestAI_DefenseTick()
    end
    objs1.spotted[tank1] = nil
    for _ = 1, 2 do
        env1.V2_BestAI_DefenseTick()
    end
    confirm(#orders1.arty == 0 and #orders1.attacks == 0)
    for i = 1, #receipts1 do
        confirm(receipts1[i] ~= 'AI.V2_TEST_def_arty' and receipts1[i] ~= 'AI.V2_TEST_counterattack')
    end

    -- Missing rear trench must not yield on tank contact; HOLD_NO_REAR arty leaves arty_prep_done false.
    local env2, orders2, receipts2, _, objs2 = make_live_env({ no_rear = true })
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env2)
    if not dir then
        env2.V2_BestAI_AttachWitness(Witness.create(env2.require))
    end
    env2.LoadGameplayData('AI.data.DefaultData')
    env2.OffenseManager:Init(1, objs2.gd)
    objs2.gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    local tank2 = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 1800 }
    objs2.spotted[tank2] = true
    env2.V2_BestAI_DefenseTick()
    env2.V2_BestAI_DefenseTick()
    confirm(#orders2.garrisons == 0)
    confirm(env2.V2_BestAI_StoreRoot().slots.enemy_commander.data.arty_prep_done == false)
    for i = 1, #receipts2 do
        confirm(receipts2[i] ~= 'AI.V2_TEST_yield_fallback')
    end

    -- PurchaseTrenches fault triggers rollback and emits fortify_fault.
    local env3, _, receipts3, _, objs3 = make_live_env({ fortify_fail = true })
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env3)
    if not dir then
        env3.V2_BestAI_AttachWitness(Witness.create(env3.require))
    end
    env3.LoadGameplayData('AI.data.DefaultData')
    confirm(env3.PreBattleManager:PurchaseTrenches(1, 500, {}) == nil)
    confirm(env3.PreBattleManager:Supplement(0, 100) == 50)
    confirm(receipts3[#receipts3] == 'AI.V2_TEST_fortify_fault')
    confirm(objs3.gd.Currency_CampaignMinimumSupplement == 0)
end

local function has_receipt(receipts, name)
    for i = 1, #receipts do
        if receipts[i] == name then
            return true
        end
    end
    return false
end

local function boot_live_defense_env(opts, total_companies)
    local env, orders, receipts, timers, objs = make_live_env(opts)
    for i = 3, total_companies or 2 do
        local co = { id = 10 + i, owner = 1, hp = 100 }
        objs.def_companies[i] = co
        objs.by_id[co.id] = co
    end
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    if not dir then
        env.V2_BestAI_AttachWitness(Witness.create(env.require, env.PGServer))
    end
    env.LoadGameplayData('AI.data.DefaultData')
    env.OffenseManager:Init(1, objs.gd)
    objs.gd.GamePhase = 'GAME_PHASE_TACTICAL_BATTLE'
    return env, orders, receipts, timers, objs
end

local function test_combat_loss_attrition_and_decay()
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 2)
    -- Ticks 1-2 settle baseline (ignore deployment HP jitter).
    env.V2_BestAI_DefenseTick()
    objs.c1.hp = 96
    env.V2_BestAI_DefenseTick()
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min == 0)

    -- Tick 3: minor real HP drop on surviving company raises losses_per_min, then decays < 0.01 to 0.
    objs.c1.hp = 95
    env.V2_BestAI_DefenseTick()
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min > 0)
    for _ = 1, 12 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min == 0)

    -- Transferring a company out of DefensiveCompanies without damage (ScoutCheck) MUST stay HOLD.
    objs.def_companies[2] = nil
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 0)
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min == 0)

    -- Real HP drop on surviving company (95 -> 45) trips yield + trigger_losses + read_l1,
    -- while occupied fwd with no cleared enemy refuses artillery (#orders.arty == 0).
    objs.c1.hp = 45
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 1 and #orders.arty == 0)
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1'))

    -- Multi-step drop through live V2_BestAI_DefenseTick (update_peak_hp retains peak=100):
    -- dropping 45 -> 1 -> 0 must add ~0.03 on the final 1 -> 0 tick, NOT a full ~3.0 spike.
    objs.c1.hp = 1
    env.V2_BestAI_DefenseTick()
    local before_final = env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min
    objs.c1.hp = 0
    env.V2_BestAI_DefenseTick()
    local final_delta = env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min - before_final
    confirm(final_delta > 0.02 and final_delta < 0.05)
end

local function test_p220b_quiet_start_holds_60s()
    -- Replay a full 60 s (30 ticks) P220b quiet start: settle jitter, ScoutCheck transfers,
    -- spawns, count drops with zero damage, and parked distant enemy tank.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 10)
    local far_tank = { id = 90, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 6200 }
    objs.spotted[far_tank] = true

    for tick = 1, 30 do
        if tick == 2 then
            objs.def_companies[1].hp = 92
        elseif tick == 8 then
            -- Stock OffenseManager:ScoutCheck moves 3 living companies out of DefensiveCompanies.
            objs.def_companies[10] = nil
            objs.def_companies[9] = nil
            objs.def_companies[8] = nil
        elseif tick == 12 then
            local c31 = { id = 31, owner = 1, hp = 100 }
            local c32 = { id = 32, owner = 1, hp = 100 }
            objs.def_companies[8] = c31
            objs.def_companies[9] = c32
            objs.by_id[31] = c31
            objs.by_id[32] = c32
        elseif tick == 15 then
            objs.def_companies[9] = nil
        end
        env.V2_BestAI_DefenseTick()
        local st = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
        confirm(st.last_action == 'HOLD' and st.last_pressure == 0 and st.losses_per_min == 0)
    end
    confirm(#orders.garrisons == 0 and #orders.arty == 0 and #orders.attacks == 0)
    confirm(has_receipt(receipts, 'AI.V2_TEST_hold_quiet'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_hold_20s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_hold_40s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_hold_56s'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_yield_fallback'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))

    -- Tick 31: real enemy contact + real HP drop trips yield + def_arty onto assaulting tank (no friendly fire).
    local tank = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 50, y = 1800 }
    objs.spotted[tank] = true
    objs.c1.hp = 52
    env.V2_BestAI_DefenseTick()
    confirm(#orders.garrisons == 1 and #orders.arty == 1 and orders.arty[1].y == tank.y)
    confirm(has_receipt(receipts, 'AI.V2_TEST_yield_fallback'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_def_arty'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_tank'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1'))
end

local function test_flank_sector_threat_and_post_tick28()
    -- Verify ticks keep running well past tick 28 (through tick 70 / 140s) with 20s heartbeats,
    -- and an enemy tank assaulting a non-furthest flank trench (Z vs X) yields THAT trench + local rear.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 4)
    local fwd_far = { id = 301, owner = 1, kind = 'TRENCH_BASIC', x = -3000, y = 1200 }
    local fwd_flank = { id = 302, owner = 1, kind = 'TRENCH_BASIC', x = 2000, y = 1000 }
    local rear_flank = { id = 303, owner = 1, kind = 'TRENCH_BASIC', x = 1800, y = 400 }
    objs.gd.Assets.DefensiveTrenches = { fwd_far, fwd_flank, rear_flank, objs.rear }

    for _ = 1, 70 do
        env.V2_BestAI_DefenseTick()
    end
    local st70 = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st70.live_ticks == 70 and st70.last_action == 'HOLD' and #orders.garrisons == 0)
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_20s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_60s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_80s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_100s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_120s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_tick_140s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_act_hold'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_p00'))

    -- Tick 71: enemy Mark IV tank assaults fwd_flank (5000+ units away from fwd_far).
    local flank_tank = { id = 391, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 2000, y = 1800 }
    objs.spotted[flank_tank] = true
    env.V2_BestAI_DefenseTick()
    local st71 = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st71.live_ticks == 71 and st71.yielded == true and st71.yielded_trench_id == fwd_flank.id)
    confirm(#orders.garrisons >= 1 and orders.garrisons[1].tr == rear_flank.id)
    confirm(#orders.arty == 1 and orders.arty[1].x == flank_tank.x and orders.arty[1].y == flank_tank.y)
    confirm(has_receipt(receipts, 'AI.V2_TEST_yield_fallback'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_def_arty'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_act_yield'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_tank'))

    -- Post-yield flank retake must stage from local rear_flank, NOT distant fwd_far.
    local flank_co = { id = 311, owner = 1, hp = 100 }
    local far_co = { id = 312, owner = 1, hp = 100 }
    env.PGGame.Get_Companies_Occupying_Trench = function(tr, set)
        if tr == rear_flank then
            set[1] = flank_co
        elseif tr == fwd_far then
            set[1] = far_co
        end
    end
    objs.spotted[flank_tank] = nil
    env.V2_BestAI_DefenseTick()
    env.V2_BestAI_DefenseTick()
    confirm(#orders.attacks == 1 and orders.attacks[1].c == flank_co.id)
    confirm(orders.attacks[1].x == fwd_flank.x and orders.attacks[1].y == fwd_flank.y)
    confirm(has_receipt(receipts, 'AI.V2_TEST_counterattack'))
end

local function test_non_forced_persona_locks_across_battle()
    -- Without a forced TEST persona, PurchaseTrenches and OffenseManager:Init keep one locked persona.
    local env, _, _, _, objs = make_live_env()
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    env.V2_BestAI_AttachWitness(nil)
    env.LoadGameplayData('AI.data.DefaultData')
    env.PreBattleManager:PurchaseTrenches(1, 500, {})
    local first_id = env.V2_BestAI_StoreRoot().slots.enemy_commander.data.persona_id
    confirm(type(first_id) == 'string')
    env.OffenseManager:Init(1, objs.gd)
    local second_id = env.V2_BestAI_StoreRoot().slots.enemy_commander.data.persona_id
    confirm(second_id == first_id)
end

local function test_stock_tgwai_replay()
    if not source then
        return
    end
    local receipts = {}
    -- Verify the sealed script loads cleanly against real stock AI.TGWAI exports in a sandboxed env.
    local stock_env = sandbox()
    stock_env.PGGame = {
        Get_Is_Campaign = function()
            return false
        end,
        Register_Global_Signal = function() end,
        Create_Timer = function()
            return {}
        end,
        Start_Timer = function() end,
        Is_Timer_Active = function()
            return false
        end,
        Stop_Timer = function() end,
    }
    stock_env.PGAI = {
        Get_Local_Player = function()
            return 1
        end,
    }
    stock_env.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return 0
        end,
    }
    stock_env.Misc = {
        GetObjectsInRadius = function()
            return {}
        end,
        IsObjectValid = function()
            return false
        end,
    }
    local imports = {
        ['Libs.PGGame'] = stock_env.PGGame,
        ['Libs.AI.PGAI'] = stock_env.PGAI,
        ['Libs.PGServer'] = stock_env.PGServer,
        ['Design.Misc'] = stock_env.Misc,
    }
    stock_env.PG_Import = function(name)
        if imports[name] ~= nil then
            return imports[name]
        end
        return {
            Init = function() end,
            ScoutCheck = function() end,
            PurchaseTrenches = function()
                return 0
            end,
            Supplement = function()
                return 0
            end,
            AllocateDefenses = function() end,
            AllocateTrenches = function() end,
            LaunchAirMission = function() end,
        }
    end
    stock_env.PG_Require = stock_env.PG_Import
    local local_mods = {
        ['V2.Core'] = Core,
        ['V2.Store'] = Store,
        ['V2.Util'] = Util,
        ['V2.Mechanics.enemy_commanderData'] = CommanderData,
        ['V2.Mechanics.enemy_commander'] = Commander,
        ['AI.V2_Strategies.V2_AI_Fortify'] = Fortify,
        ['AI.V2_Strategies.V2_AI_Defense'] = Defense,
        ['AI.V2_TESTAiStage1'] = Witness,
    }
    local stock_mods = {
        ['AI.TGWAI'] = 'lua/AI/TGWAI.lua',
        ['AI.AICommon'] = 'lua/AI/AICommon.lua',
        ['AI.AITarget'] = 'lua/AI/AITarget.lua',
        ['AI.AIThreat'] = 'lua/AI/AIThreat.lua',
        ['AI.AIGoal'] = 'lua/AI/AIGoal.lua',
        ['AI.data.ModCompanyData'] = 'lua/AI/data/ModCompanyData.lua',
    }
    stock_env.require = function(name)
        if stock_mods[name] ~= nil then
            return load(source .. stock_mods[name], stock_env)
        end
        if local_mods[name] ~= nil then
            return local_mods[name]
        end
        if string.sub(name, 1, 11) == 'AI.V2_TEST_' then
            receipts[#receipts + 1] = name
            return true
        end
        error('unexpected require in stock replay: ' .. tostring(name))
    end
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', stock_env)
    confirm(type(stock_env.InitializeAI) == 'function' and type(stock_env.LoadGameplayData) == 'function')
    confirm(#receipts == 1 and receipts[1] == 'AI.V2_TEST_delegate_ok')
end

local function test_gradual_peak_hp_loss()
    local steps = { 100, 80, 60, 40, 20, 1, 0 }
    local peak_map = { [11] = 100 }
    local sum_loss = 0
    for i = 2, #steps do
        local step_loss = Defense.compute_present_hp_loss(
            { [11] = steps[i - 1] },
            { [11] = steps[i] },
            peak_map
        )
        sum_loss = sum_loss + step_loss
        if i == #steps then
            -- Final 1 -> 0 HP drop must score ~0.03, never a full 3.0 company loss.
            confirm(step_loss > 0.02 and step_loss < 0.05)
        end
    end
    confirm(sum_loss > 2.95 and sum_loss < 3.05)
    -- Living wounded company stepping outside DEF_SECTOR_LOSS_RADIUS (still in alive_ids) must score 0!
    local walker_loss = Defense.compute_present_hp_loss({ [11] = 92 }, {}, { [11] = 100 }, { [11] = true })
    confirm(walker_loss == 0)
    -- Same wounded company truly dead/invalid (absent from alive_ids) scores its remaining lethal drop.
    local dead_loss = Defense.compute_present_hp_loss({ [11] = 92 }, {}, { [11] = 100 }, {})
    confirm(dead_loss > 2.7 and dead_loss < 2.8)
end

local function test_p220d_log_replay()
    -- Offline replay of the exact P220d failure window (25 Dec 09:59:51..10:00:45 UTC):
    -- 1. Stock Is_Object_In_State(..., 'IsInBrush') returning nil must NOT drop visible enemies.
    -- 2. Jaeger Elite 22964 pulled out of DefensiveCompanies by ScoutCheck into OwnedForces at Z's wire
    --    (still within DEF_SECTOR_LOSS_RADIUS of Z) takes 450->300->120->deleted while 2 Mark IV tanks
    --    in EnemyForces fire from outer wire standoff (d=2100 from Z, Can_See=true, NOT in SpottedEnemyCompanies).
    -- 3. Meanwhile a healthy scout deep across the river (d=6200) and a parked river tank (d=5200) stay quiet.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 4)
    local fwd_z = { id = 401, owner = 1, kind = 'TRENCH_BASIC', x = 2000, y = 1000 }
    local rear_z = { id = 402, owner = 1, kind = 'TRENCH_BASIC', x = 1800, y = 300 }
    objs.gd.Assets.DefensiveTrenches = { fwd_z, rear_z }
    local jaeger = { id = 22964, owner = 1, hp = 450, x = 2000, y = 1700 }
    local deep_scout = { id = 22999, owner = 1, hp = 450, x = 2000, y = 7200 }
    objs.def_companies[1] = jaeger
    local owned_list = { { gameReference = jaeger }, { gameReference = deep_scout } }
    objs.gd.OwnedForces = {
        GetList = function()
            return owned_list
        end,
    }
    local mk4_a = { id = 31852, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 2000, y = 3100 }
    local river_tank = { id = 31899, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 2000, y = 6200 }
    local enemy_list = { { gameReference = river_tank } }
    objs.gd.EnemyForces = {
        GetList = function()
            return enemy_list
        end,
    }
    env.PGGame.Is_Object_In_State = function(_, state)
        if state == 'IsInBrush' then
            return nil
        end
        return false
    end

    -- Quiet settle through tick 10 (t020): ScoutCheck pulls healthy jaeger out of DefensiveCompanies
    -- + deep_scout takes fire across river -> t020_p00 + t020_l0, zero false losses.
    for tick = 1, 10 do
        if tick == 4 then
            objs.def_companies[1] = nil
        elseif tick == 5 then
            deep_scout.hp = 200
        end
        env.V2_BestAI_DefenseTick()
        local st = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
        confirm(st.last_action == 'HOLD' and st.last_pressure == 0 and st.losses_per_min == 0)
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST_t020_p00') and has_receipt(receipts, 'AI.V2_TEST_t020_l0'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_t020_tank'))

    -- Contact at Z (10:00:17..39): Mark IV drives to wire standoff (d=2100), Jaeger 22964 takes real hits then dies.
    enemy_list[2] = { gameReference = mk4_a }
    jaeger.hp = 300
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_tank'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_act_yield'))
    confirm(#orders.garrisons >= 1 and orders.garrisons[1].tr == rear_z.id)
    confirm(#orders.arty >= 1 and orders.arty[1].x == mk4_a.x and orders.arty[1].y == mk4_a.y)

    -- Lethal vanish of already-wounded 22964 between ticks counts remaining HP drop cleanly;
    -- reaching tick 20 (t040) emits tick-stamped t040_l1 + t040_tank proving live reading at that mark.
    jaeger.destroyed = true
    owned_list[1] = nil
    local before_kill = env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min
    env.V2_BestAI_DefenseTick()
    confirm(env.V2_BestAI_StoreRoot().slots.enemy_commander.data.losses_per_min > before_kill)
    for _ = 13, 20 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST_t040_l1') and has_receipt(receipts, 'AI.V2_TEST_t040_tank'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_in_see_y') and has_receipt(receipts, 'AI.V2_TEST_t040_e1'))
end

local function make_french_woods_sector_trenches()
    local hq = { id = 499, owner = 1, kind = 'TRENCH_HQ', x = -8620, y = 10820 }
    local tr_x = { id = 500, owner = 1, kind = 'TRENCH_BASIC', x = -5000, y = 2820 }
    local tr_y = { id = 504, owner = 1, kind = 'TRENCH_BASIC', x = 0, y = 2820 }
    local tr_w = { id = 501, owner = 1, kind = 'TRENCH_BASIC', x = 3860, y = 2820 }
    local tr_e = { id = 502, owner = 1, kind = 'TRENCH_BASIC', x = 7700, y = 2820 }
    local tr_r = { id = 503, owner = 1, kind = 'TRENCH_BASIC', x = 6740, y = 4420 }
    return hq, tr_x, tr_y, tr_w, tr_e, tr_r
end

local function test_p220e_real_map_scale_replay()
    -- Offline replay of the exact P220e French Woods world coordinates (25 Dec 10:50:15..10:51:13 UTC):
    -- German front trenches at Z: (3860, 2820) & (7700, 2820), rear (6740, 4420), HQ (-8620, 10820).
    -- 1. Stock ScoutCheck is switched off on defence (never pulls 6164 out of DefensiveCompanies).
    -- 2. Quiet start (10:50:15): south-bank British tanks at (5311, -2774), d=5780, Can_See=false -> quiet HOLD.
    -- 3. Contact (10:50:41..10:51:06): Mark IV at (5377, 218) (d=3012, Can_See=true) + German Elite 6164
    --    at wire breach (5700, -200) (d=3536) taking hits -> fires read_l1, trigger_losses, trigger_tank,
    --    trigger_contest, act_yield onto rear (6740, 4420), def_arty onto Mark IV, and input receipts
    --    in_see_y + t020_e0 + t020_c4 + t040_e1 + t040_c4.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 4)
    -- Stock ScoutCheck is switched off on defence (never pulls defenders off Z).
    env.OffenseManager:ScoutCheck()
    confirm((orders.scouts or 0) == 0)
    -- Include Sector X/Y front-line trenches (radially closer to NW HQ) to verify they are
    -- never misclassified as rear trenches behind Sector Z's front line.
    local hq, tr_x, tr_y, tr_w, tr_e, tr_r = make_french_woods_sector_trenches()
    objs.gd.MyHQTrench = hq
    objs.gd.Assets.DefensiveTrenches = { tr_x, tr_y, tr_w, tr_e, tr_r }
    local elite_6164 = { id = 6164, owner = 1, hp = 450, x = 5700, y = -200 }
    objs.def_companies[1] = nil
    objs.gd.OwnedForces = {
        GetList = function()
            return { { gameReference = elite_6164 } }
        end,
    }
    local mk4 = { id = 14300, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 5311, y = -2774 }
    objs.gd.EnemyForces = {
        GetList = function()
            return { { gameReference = mk4 } }
        end,
    }
    env.PGServer.Can_See_Position = function(_, _, y)
        return y > -2000
    end
    for _ = 1, 10 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST_in_see_y'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_t020_e0') and has_receipt(receipts, 'AI.V2_TEST_t020_c4'))
    confirm(
        not has_receipt(receipts, 'AI.V2_TEST_trigger_tank') and not has_receipt(receipts, 'AI.V2_TEST_read_l1')
    )

    -- Advance Mark IV into wire breach (5377, 218) with Can_See=true and wound 6164 at (5700, -200).
    mk4.x, mk4.y = 5377, 218
    elite_6164.hp = 260
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1') and has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(
        has_receipt(receipts, 'AI.V2_TEST_trigger_tank') and has_receipt(receipts, 'AI.V2_TEST_trigger_contest')
    )
    confirm(has_receipt(receipts, 'AI.V2_TEST_act_yield'))
    confirm(#orders.garrisons >= 1 and orders.garrisons[1].tr == tr_r.id)
    confirm(#orders.arty >= 1 and orders.arty[1].x == 5377 and orders.arty[1].y == 218)
    for _ = 12, 20 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST_t040_e1') and has_receipt(receipts, 'AI.V2_TEST_t040_c4'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_t040_tank') and has_receipt(receipts, 'AI.V2_TEST_t040_l1'))
    env.V2_BestAI_Rollback()
    env.OffenseManager:ScoutCheck()
    confirm(orders.scouts == 1)

    -- Multi-sector staging rear picks Sector Z's actual rear (tr_r), not radially closer Sector Y (tr_y).
    confirm(Defense.find_staging_rear(env.PGGame, objs.gd, tr_w.id, tr_w.x, tr_w.y) == tr_r)
    -- Multi-sector front-only (no rear trenches left): Sector X/Y must never be picked as rear.
    objs.gd.Assets.DefensiveTrenches = { tr_x, tr_y, tr_w, tr_e }
    local fwd_only, rear_only = Defense.find_threatened_forward_and_rear({
        game = env.PGGame,
        server = env.PGServer,
        data = objs.gd,
    })
    confirm(fwd_only == tr_w and rear_only == nil)

    -- In attack mode (OffensiveMode = true), ScoutCheck still delegates to stock until Stage 2 replaces it.
    local atk_env, atk_orders, _, _, atk_objs = make_live_env()
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', atk_env)
    atk_env.V2_BestAI_AttachWitness(nil)
    atk_objs.gd.OffensiveMode = true
    atk_env.OffenseManager:Init(1, atk_objs.gd)
    atk_env.OffenseManager:ScoutCheck()
    confirm(atk_orders.scouts == 1)

    -- Historical Battles (IsNotHistorical = false) and Tutorials (TutorialActive = true) delegate to stock.
    local hist_env, hist_orders, _, _, hist_objs = make_live_env()
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', hist_env)
    hist_objs.gd.OffensiveMode = false
    hist_objs.gd.IsNotHistorical = false
    hist_env.OffenseManager:Init(1, hist_objs.gd)
    hist_env.OffenseManager:ScoutCheck()
    confirm(hist_orders.scouts == 1)
    hist_objs.gd.IsNotHistorical = true
    hist_objs.gd.TutorialActive = true
    hist_env.OffenseManager:ScoutCheck()
    confirm(hist_orders.scouts == 2)
end

local function test_whole_army_watch_and_nearest_segment()
    -- Verifies whole-army watch, real build 17044257 barbed wire/spurs, perpendicular firing-trench
    -- segment geometry, far-sector move classification, aircraft sortie exclusion, and role mapping.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 4)
    local hq, tr_x, _, tr_w, _, tr_r = make_french_woods_sector_trenches()
    objs.gd.MyHQTrench = hq
    local spur_z = { id = 510, owner = 1, kind = 'TRENCH_SPUR_MG_CONCRETE_GERMAN_04', x = 5300, y = 1200 }
    local wire_z = { id = 511, owner = 1, kind = 'GRID_PLACE_BARBWIRE_00', x = 5400, y = 900 }
    local aa_z = { id = 512, owner = 1, kind = 'TRENCH_SPUR_ANTIAIR_GERMAN_00', x = 5100, y = 1400 }
    local non_bldg = {
        id = 513,
        owner = 1,
        kind = 'GRID_PLACE_BARBWIRE_00',
        class = 'Company',
        x = 5400,
        y = 900,
    }
    objs.gd.Assets.DefensiveTrenches = { tr_x, tr_w, tr_r }
    objs.def_companies[1] = nil
    objs.def_companies[2] = nil
    objs.def_companies[3] = nil

    -- Two AI companies NOT in DefensiveCompanies or OwnedForces (only visible via whole-army engine scan).
    local far_scout = { id = 7001, owner = 1, hp = 450, x = 5300, y = -6500 }
    local wire_guard = { id = 7002, owner = 1, hp = 450, x = 5400, y = 700 }
    local fighter =
        { id = 7003, owner = 1, kind = 'COMPANY_AIRCRAFT_GERMAN_FIGHTER', hp = 450, x = 3860, y = 2820 }
    local enemy_co = { id = 7099, owner = 2, hp = 450, x = 5400, y = -6600 }
    local engine_companies = { far_scout, wire_guard, fighter, enemy_co }
    env.PGGame.Collect_Objects_By_Classification = function(set, kind)
        if kind == 'Company' then
            for i = 1, #engine_companies do
                set[#set + 1] = engine_companies[i]
            end
        end
    end
    local player_scans = 0
    env.PGGame.Collect_Player_Objects = function(set, player)
        if player == objs.gd.AIPlayer then
            player_scans = player_scans + 1
            set[#set + 1] = tr_x
            set[#set + 1] = tr_w
            set[#set + 1] = tr_r
            set[#set + 1] = spur_z
            set[#set + 1] = wire_z
            set[#set + 1] = aa_z
            set[#set + 1] = non_bldg
        end
    end

    -- Quiet settle ticks: zero losses anywhere; each tick performs only 1 Collect_Player_Objects scan.
    -- Also verify load_line_points includes real wire/spurs and omits non-Building objects within link radius.
    local line_pts = Defense.load_line_points(env.PGGame, objs.gd)
    local has_wire, has_non_bldg = false, false
    for i = 1, #line_pts do
        if line_pts[i].id == wire_z.id then
            has_wire = true
        elseif line_pts[i].id == non_bldg.id then
            has_non_bldg = true
        end
    end
    confirm(has_wire and not has_non_bldg)
    player_scans = 0
    for _ = 1, 10 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(player_scans == 10)
    confirm(not has_receipt(receipts, 'AI.V2_TEST_in_bleed_far'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_read_l1'))

    -- Friendly aircraft taking AA damage over front trench and despawning at sortie end must NOT count
    -- as front-line sector attrition or trigger a false yield.
    fighter.hp = 300
    env.V2_BestAI_DefenseTick()
    engine_companies = { far_scout, wire_guard, enemy_co }
    env.V2_BestAI_DefenseTick()
    confirm(not has_receipt(receipts, 'AI.V2_TEST_read_l1'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_act_yield'))

    -- Far-off scout across the river takes heavy losses: tracked as bleeding_elsewhere (in_bleed_far),
    -- NEVER drops silently, and NEVER causes a false trench yield (still act_hold, no read_l1/trigger_losses).
    far_scout.hp = 200
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_in_bleed_far'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_read_l1'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_act_yield'))
    for _ = 14, 20 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST_t040_bf1'))

    -- Verify resolve_company_sector handles in-sector -> out-of-sector move (`cur_sector[id] == false`)
    -- both when `prev_sector` held a trench ID and when `prev_sector == nil`.
    local s_move, f_move, by_move = Defense.compute_classified_hp_loss(
        { [7100] = 450 },
        { [7100] = 250 },
        { [7100] = 450 },
        { [7100] = true },
        { [7100] = 501 },
        { [7100] = false }
    )
    confirm(s_move == 0 and f_move > 0 and by_move[501] == nil)
    local s_nil, f_nil = Defense.compute_classified_hp_loss(
        { [7100] = 450 },
        { [7100] = 250 },
        { [7100] = 450 },
        { [7100] = true },
        nil,
        { [7100] = false }
    )
    confirm(s_nil == 0 and f_nil > 0)

    -- Now enemy tank advances to (5377, -2500): d_hub(tr_w)=5533 > 4200, but d_spur(5300,1200)=3701 <= 4200!
    -- Place a friendly fighter right over the tank to verify airborne support does NOT block defensive artillery.
    local mk4 = { id = 14301, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 5377, y = -2500 }
    local flyover =
        { id = 7004, owner = 1, kind = 'COMPANY_AIRCRAFT_GERMAN_FIGHTER', hp = 450, x = 5377, y = -2500 }
    engine_companies = { far_scout, wire_guard, flyover, enemy_co }
    objs.gd.EnemyForces = {
        GetList = function()
            return { { gameReference = mk4 } }
        end,
    }
    env.PGServer.Can_See_Position = function()
        return true
    end
    wire_guard.hp = 200
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1') and has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_trigger_tank') and has_receipt(receipts, 'AI.V2_TEST_act_yield'))
    confirm(#orders.garrisons >= 1 and orders.garrisons[1].tr == tr_r.id)
    confirm(#orders.arty >= 1)
end

local function test_trench_segment_facing_and_roles()
    -- 1. 1,920-unit firing-trench segment geometry (perpendicular to Get_Object_Facing):
    --    In build 17044257, east-west firing trenches face 270 deg (south) or 90 deg (north).
    --    Tank at (8800, 2820) is d_hub=4940 > 4200 from (3860, 2820), yet d_seg=3980 <= 4200 from
    --    the east endpoint (4820, 2820); negative control south at (3860, -1800) is d=4620 > 4200.
    local env, _, receipts, _, objs = boot_live_defense_env(nil, 4)
    local hq, _, _, tr_w, _, tr_r = make_french_woods_sector_trenches()
    objs.gd.MyHQTrench = hq
    objs.gd.Assets.DefensiveTrenches = { tr_w, tr_r }
    local mk4 = { id = 14301, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 8800, y = 2820 }
    objs.gd.EnemyForces = {
        GetList = function()
            return { { gameReference = mk4 } }
        end,
    }
    env.PGServer.Can_See_Position = function()
        return true
    end
    ---@type integer?
    local cur_facing = 270
    env.PGGame.Get_Object_Facing = function()
        return cur_facing
    end
    local function senses_tank(x, y)
        mk4.x, mk4.y = x, y
        local tank_threat = Defense.observe_threat({
            game = env.PGGame,
            server = env.PGServer,
            data = objs.gd,
        }, tr_w)
        return tank_threat
    end
    for _, ew_deg in ipairs({ 270, 90 }) do
        cur_facing = ew_deg
        confirm(senses_tank(8800, 2820) == true)
        confirm(senses_tank(3860, -1800) == false)
    end
    -- North-south trench facing east (0 deg): south tank at (3860, -1800) has d_seg=3660 <= 4200,
    -- while east tank at (8800, 2820) has d_seg=4940 > 4200.
    cur_facing = 0
    confirm(senses_tank(3860, -1800) == true)
    confirm(senses_tank(8800, 2820) == false)
    -- Oblique trench (facing 45 deg -> span runs NW-SE): SE point (4539, 2141) reaches tank at (7400, -700).
    cur_facing = 45
    confirm(senses_tank(7400, -700) == true)
    -- Without facing (hub fallback), the east tank at d_hub=4940 is outside 4200.
    cur_facing = nil
    confirm(senses_tank(8800, 2820) == false)

    -- 2. Mod/DLC unknown type, stock ObjectsToTrack categories, and antitank infantry ordering.
    objs.gd.ObjectsToTrack.COMPANY_WHIPPET_MOD = 'TANK_LIGHT'
    objs.gd.ObjectsToTrack.COMPANY_STORM_MOD = 'INFANTRY_STORMTROOPER'
    objs.gd.ObjectsToTrack.COMPANY_HOW_MOD = 'ARTILLERY_HEAVY'
    local flyover =
        { id = 7004, owner = 1, kind = 'COMPANY_AIRCRAFT_GERMAN_FIGHTER', hp = 450, x = 5377, y = -2500 }
    local r_lt, k_lt = Defense.classify_company_role(env.PGGame, objs.gd, { kind = 'COMPANY_WHIPPET_MOD' })
    local r_st, k_st = Defense.classify_company_role(env.PGGame, objs.gd, { kind = 'COMPANY_STORM_MOD' })
    local r_ah, k_ah = Defense.classify_company_role(env.PGGame, objs.gd, { kind = 'COMPANY_HOW_MOD' })
    local r_at, k_at =
        Defense.classify_company_role(env.PGGame, objs.gd, { kind = 'COMPANY_ANTITANK_INFANTRY' })
    local r_fl, k_fl = Defense.classify_company_role(env.PGGame, objs.gd, { kind = 'COMPANY_FLAMETHROWER_01' })
    local r_air, k_air = Defense.classify_company_role(env.PGGame, objs.gd, flyover)
    confirm(r_lt == 'tank' and k_lt == true)
    confirm(r_st == 'infantry' and k_st == true)
    confirm(r_ah == 'artillery' and k_ah == true)
    confirm(r_at == 'infantry' and k_at == true)
    confirm(r_fl == 'infantry' and k_fl == true)
    confirm(r_air == 'support' and k_air == true)
    local mod_co = { id = 7050, owner = 1, kind = 'COMPANY_MOD_CYCLE_SQUAD_01', hp = 450, x = 5400, y = 700 }
    local role_unk, known_unk = Defense.classify_company_role(env.PGGame, objs.gd, mod_co)
    confirm(role_unk == 'infantry' and known_unk == false)
    local role_tk, known_tk = Defense.classify_company_role(env.PGGame, objs.gd, mk4)
    confirm(role_tk == 'tank' and known_tk == true)
    env.PGGame.Collect_Objects_By_Classification = function(set, kind)
        if kind == 'Company' then
            set[#set + 1] = mod_co
        end
    end
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_in_role_unknown'))
end

local function test_p220f_wave2_object_damaged_and_wiped_company_replay()
    -- Replays P220f Wave 2: (1) PGGame.Get_Company_Health stays constant 1.0 across ticks while
    -- additive ObjectHealthChanged (`V2_BestAI_ObjectDamaged`) fires -> read_l1, trigger_losses, dmg_sig, hp_frac;
    -- (2) Engine-deleted ground company at constant 1.0 HP senses wipe without double-counting 100->0->deleted;
    -- (3) Support aircraft despawn emits 0 false loss; far non-defensive ObjectHealthChanged feeds in_bleed_far only;
    -- (4) Register_Object_Signal nil return retries cleanly; linear peak-HP damage scaling; ticks reach t300.
    local env, orders, receipts, _, objs = boot_live_defense_env(nil, 2)
    local inf_co = { id = 15649, owner = 1, kind = 'COMPANY_INFANTRY_GERMAN_ELITE', hp = 1.0, x = 50, y = 1100 }
    local fighter = { id = 4328, owner = 1, kind = 'COMPANY_AIRCRAFT_GERMAN_RECON', hp = 1.0, x = 50, y = 1100 }
    local far_co =
        { id = 15651, owner = 1, kind = 'COMPANY_INFANTRY_GERMAN_RIFLE', hp = 1.0, x = 6000, y = 6000 }
    objs.by_id[inf_co.id] = inf_co
    objs.by_id[fighter.id] = fighter
    objs.by_id[far_co.id] = far_co
    local live_cos = { inf_co, fighter, far_co }
    objs.def_companies[1], objs.def_companies[2] = inf_co, nil
    env.PGGame.Collect_Objects_By_Classification = function(set, kind)
        if kind == 'Company' then
            for i = 1, #live_cos do
                set[#set + 1] = live_cos[i]
            end
        end
    end
    -- Simulate Register_Object_Signal returning nil once (engine refusal) -> must NOT mark registered, retries!
    local orig_reg = env.PGGame.Register_Object_Signal
    local fail_once = true
    env.PGGame.Register_Object_Signal = function(obj, sig, fn, ud)
        if fail_once and obj == inf_co then
            fail_once = false
            return nil
        end
        return orig_reg(obj, sig, fn, ud)
    end
    env.OffenseManager:Init(1, objs.gd)
    -- Tick 1: inf_co registration returns nil (far_co registers); Tick 2: inf_co retries and succeeds.
    env.V2_BestAI_DefenseTick()
    confirm(#objs.signals == 1 and objs.signals[1].obj == far_co)
    env.V2_BestAI_DefenseTick()
    confirm(
        #objs.signals == 2 and objs.signals[2].obj == inf_co and objs.signals[2].sig == 'ObjectHealthChanged'
    )
    confirm(has_receipt(receipts, 'AI.V2_TEST_hp_frac') and not has_receipt(receipts, 'AI.V2_TEST_read_l1'))
    confirm(not has_receipt(receipts, 'AI.V2_TEST_dmg_sig'))
    confirm(string.find(orders.logs[1], 'sh=15649:1', 1, true) ~= nil)

    -- Support aircraft despawns at full HP: must NOT trigger read_l1.
    live_cos[2] = nil
    objs.by_id[fighter.id] = nil
    env.V2_BestAI_DefenseTick()
    confirm(not has_receipt(receipts, 'AI.V2_TEST_read_l1'))

    -- Distant non-defensive company takes ObjectHealthChanged: feeds in_bleed_far WITHOUT triggering read_l1!
    objs.signals[1].fn({ Object = far_co, OldHealth = 600, NewHealth = 420 }, nil)
    env.V2_BestAI_DefenseTick()
    confirm(
        has_receipt(receipts, 'AI.V2_TEST_in_bleed_far') and not has_receipt(receipts, 'AI.V2_TEST_read_l1')
    )

    -- Linear peak-HP scaling: 600 -> 300 -> 0 in two callbacks sums to 3.0 (not 1.5 + 3.0 = 4.5)!
    local pend = { sector_loss = 0, far_loss = 0, hits = 0, by_sector = {} }
    local dmg_peaks = {}
    confirm(
        Defense.record_damage_event(
            env.PGGame,
            objs.gd,
            pend,
            { Object = inf_co, OldHealth = 600, NewHealth = 300 },
            nil,
            nil,
            { [inf_co.id] = 3 },
            dmg_peaks
        )
    )
    confirm(
        Defense.record_damage_event(
            env.PGGame,
            objs.gd,
            pend,
            { Object = inf_co, OldHealth = 300, NewHealth = 0 },
            nil,
            nil,
            { [inf_co.id] = 3 },
            dmg_peaks
        )
    )
    confirm(math.abs(pend.sector_loss - 3.0) < 0.001)

    -- Wave 2: engine fires registered ObjectHealthChanged on defender while Get_Company_Health stays 1.0!
    objs.signals[2].fn({ Object = inf_co, OldHealth = 600, NewHealth = 420 }, nil)
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST_dmg_sig'))
    confirm(has_receipt(receipts, 'AI.V2_TEST_read_l1') and has_receipt(receipts, 'AI.V2_TEST_trigger_losses'))

    -- Rollback cleanly unregisters our signal handles.
    env.V2_BestAI_Rollback()
    confirm(objs.signals[1].active == false and objs.signals[2].active == false)

    -- 100 -> 0 -> engine-deleted two-tick sequence must NOT double-count a second 3.0 wipe on deletion!
    local sec_drop = Defense.compute_classified_hp_loss(
        { [55] = 100 },
        { [55] = 0 },
        { [55] = 100 },
        { [55] = true },
        { [55] = 3 },
        { [55] = 3 },
        { [55] = true },
        env.PGGame
    )
    confirm(math.abs(sec_drop - 3.0) < 0.001)
    local sec_del = Defense.compute_classified_hp_loss(
        { [55] = 0 },
        {},
        { [55] = 100 },
        {},
        { [55] = 3 },
        {},
        { [55] = true },
        env.PGGame
    )
    confirm(sec_del == 0)
    -- Positive branch of sum_deleted_company_losses: company deleted when Get_Company_Health was nil/0.
    local sec_nil_del = Defense.compute_classified_hp_loss(
        {},
        {},
        {},
        {},
        { [56] = 3 },
        {},
        { [56] = true },
        env.PGGame
    )
    confirm(math.abs(sec_nil_del - 3.0) < 0.001)

    -- Pure ground company wipe at constant HP (engine deletion, no ObjectHealthChanged) ALSO senses loss cleanly.
    local env2, _, receipts2, _, objs2 = boot_live_defense_env(nil, 2)
    local inf2 =
        { id = 31339, owner = 1, kind = 'COMPANY_INFANTRY_GERMAN_GRENADIER', hp = 1.0, x = 50, y = 1100 }
    objs2.by_id[inf2.id] = inf2
    objs2.def_companies[1], objs2.def_companies[2] = inf2, nil
    env2.V2_BestAI_DefenseTick()
    env2.V2_BestAI_DefenseTick()
    confirm(not has_receipt(receipts2, 'AI.V2_TEST_read_l1'))
    objs2.def_companies[1] = nil
    objs2.by_id[inf2.id] = nil
    env2.V2_BestAI_DefenseTick()
    confirm(
        has_receipt(receipts2, 'AI.V2_TEST_read_l1') and has_receipt(receipts2, 'AI.V2_TEST_trigger_losses')
    )

    -- Extended tick marks reach t300 cleanly.
    for _ = 4, 150 do
        env2.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts2, 'AI.V2_TEST_tick_160s') and has_receipt(receipts2, 'AI.V2_TEST_tick_300s'))
    confirm(has_receipt(receipts2, 'AI.V2_TEST_t300_l0'))
end

local function test_missing_hp_callback_and_missing_get_object_by_id_no_fake_losses()
    -- P222c real-engine regression: (1) ObjectHealthChanged without OldHealth/NewHealth must increment
    -- pending.hits (so dmg_sig works) without fabricating 0.25 company-equivalents per hit;
    -- (2) live PGGame without Get_Object_By_ID must NOT count a missing-from-hp_map alive company as +1.0 wipe,
    -- while a cached dead/invalid handle MUST count as +1.0 real wipe.
    local game = {
        Get_Object_ID = function(o)
            return o and o.id or nil
        end,
        Is_Object_Valid = function(o)
            return o ~= nil and o.destroyed ~= true
        end,
        Is_Object_In_State = function(o, st)
            return o ~= nil and o.dead == true and st == 'Dead'
        end,
        Get_Object_Position = function(o)
            return o.x or 0, o.y or 0
        end,
    }
    local c1 = { id = 501, x = 0, y = 2000, dead = false }
    local c2 = { id = 502, x = 0, y = 2100, dead = false }
    local pending = { sector_loss = 0, far_loss = 0, hits = 0, by_sector = {} }
    local peaks = {}
    for _ = 1, 25 do
        confirm(
            Defense.record_damage_event(game, { AIPlayer = 1 }, pending, { Object = c1 }, nil, nil, {}, peaks)
        )
    end
    confirm(pending.hits == 25)
    confirm(pending.sector_loss == 0 and pending.far_loss == 0)

    -- Explicit heal or no-op ObjectHealthChanged (NewHealth >= OldHealth) must NOT count as a combat hit.
    confirm(
        not Defense.record_damage_event(
            game,
            { AIPlayer = 1 },
            pending,
            { Object = c1, OldHealth = 200, NewHealth = 225 },
            nil,
            nil,
            {},
            peaks
        )
    )
    confirm(
        not Defense.record_damage_event(
            game,
            { AIPlayer = 1 },
            pending,
            { Object = c1, OldHealth = 200, NewHealth = 200 },
            nil,
            nil,
            {},
            peaks
        )
    )
    confirm(pending.hits == 25 and pending.sector_loss == 0)

    -- Company c1 shifts out of hp_map while still alive & valid -> zero fake wipe (no Get_Object_By_ID on game).
    local prev_hp = { [501] = 225, [502] = 225 }
    local cur_hp = { [502] = 225 }
    local peaks_map = { [501] = 225, [502] = 225 }
    local cur_alive = { [502] = true }
    local prev_sec = { [501] = 1, [502] = 1 }
    local cur_sec = { [502] = 1 }
    local prev_alive = { [501] = true, [502] = true }
    local prev_refs = { [501] = c1, [502] = c2 }
    local sec_loss, far_loss = Defense.compute_classified_hp_loss(
        prev_hp,
        cur_hp,
        peaks_map,
        cur_alive,
        prev_sec,
        cur_sec,
        prev_alive,
        game,
        prev_refs
    )
    confirm(sec_loss == 0 and far_loss == 0)

    -- Once c1 actually dies (Dead state or destroyed), cached prev_refs detects the real +3.0 (1 company) wipe.
    c1.dead = true
    local sec_dead, far_dead = Defense.compute_classified_hp_loss(
        prev_hp,
        cur_hp,
        peaks_map,
        cur_alive,
        prev_sec,
        cur_sec,
        prev_alive,
        game,
        prev_refs
    )
    confirm(sec_dead == 3.0 and far_dead == 0)

    -- P223b real-engine regression: (1) 46 per-soldier ObjectHealthChanged callbacks (OldHealth=6 -> NewHealth=0,
    -- soldier HP <= 15) on ONE Jaeger company must scale by 75 soldiers (~1.84 loss units = ~0.61 companies),
    -- NOT 46 whole companies; (2) repeated 1.0 -> 0.0 callbacks on ONE company ID are hard-capped at 3.0 loss units
    -- (1.0 company max) across dmg_totals.
    local p_sol = { sector_loss = 0, far_loss = 0, hits = 0, by_sector = {} }
    local peaks_sol, totals_sol = {}, {}
    for _ = 1, 46 do
        confirm(
            Defense.record_damage_event(
                game,
                { AIPlayer = 1 },
                p_sol,
                { Object = c1, OldHealth = 6.0, NewHealth = 0.0 },
                nil,
                nil,
                {},
                peaks_sol,
                totals_sol
            )
        )
    end
    confirm(p_sol.hits == 46 and p_sol.sector_loss > 1.8 and p_sol.sector_loss < 1.9)

    local p_cap = { sector_loss = 0, far_loss = 0, hits = 0, by_sector = {} }
    local peaks_cap, totals_cap = {}, {}
    for _ = 1, 46 do
        confirm(
            Defense.record_damage_event(
                game,
                { AIPlayer = 1 },
                p_cap,
                { Object = c2, OldHealth = 1.0, NewHealth = 0.0 },
                nil,
                nil,
                {},
                peaks_cap,
                totals_cap
            )
        )
    end
    confirm(p_cap.hits == 46 and p_cap.sector_loss == 3.0 and totals_cap[502] == 3.0)
end

local function boot_shared_defense_world(setup)
    local world = Mocks.new_tactical_world({
        offensive = false,
        hq = setup.hq,
        can_see = function(_, _, y)
            return y > -1500
        end,
    })
    world.add_object(setup.hq, 'trench')
    world.add_object(setup.fwd_trench, 'trench')
    world.add_object(setup.rear_trench, 'trench')
    for i = 1, 4 do
        world.add_object({
            id = 3000 + i,
            owner = 1,
            kind = 'COMPANY_INFANTRY_GERMAN_00',
            x = setup.fwd_trench.x + (i * 40),
            y = setup.fwd_trench.y,
            hp = 1.0,
        }, 'ai_company')
    end
    local env = sandbox()
    Mocks.bind_tactical_env(env, world, function(name)
        return load(mod_lua .. string.gsub(name, '%.', '/') .. '.lua', env)
    end, function()
        world.run_stock_scout_check(3)
    end)
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    return env, world
end

local function assert_shared_mock_contracts(world, setup)
    confirm(world.game.Get_Object_By_ID == nil)
    confirm(world.game.Is_Object_In_State(setup.assault_tank, 'IsInBrush') == nil)
    -- Non-caching Sandbox:restricted_require contract: repeated calls must re-execute without caching.
    local load_runs = 0
    local nc_req, nc_stats = Mocks.non_caching_require(function(name)
        load_runs = load_runs + 1
        return { name = name, run = load_runs }
    end)
    local first_load = nc_req('V2.Probe')
    local second_load = nc_req('V2.Probe')
    confirm(first_load ~= second_load and nc_stats.calls['V2.Probe'] == 2 and nc_stats.total == 2)
    confirm(world.require_stats ~= nil and world.require_stats.calls['AI.TGWAI'] == 1)
    -- Build-17044257 Get_Companies_Occupying_Trench populates the provided ObjectSet (not returning a table).
    local occ_set = world.game.Create_ObjectSet()
    setup.fwd_trench.occupants = { world.ai_companies[1], { id = 9999, destroyed = true } }
    world.game.Get_Companies_Occupying_Trench(setup.fwd_trench, occ_set)
    local occ_count = 0
    for occ in world.game.ObjectSet_Values(occ_set) do
        occ_count = occ_count + 1
        confirm(occ.id == world.ai_companies[1].id)
    end
    confirm(occ_count == 1)
    setup.fwd_trench.occupants = nil
    -- P233d: unknown ObjectStateIndexType names (e.g. 'Armor_Tank') must fail loudly.
    local ok_bad_state, err_bad_state = pcall(world.game.Is_Object_In_State, setup.assault_tank, 'Armor_Tank')
    confirm(ok_bad_state == false and string.find(tostring(err_bad_state), 'Armor_Tank', 1, true) ~= nil)
end

local function test_engine_contract_p220b_d_e_via_shared_mocks()
    local setup = Mocks.french_woods_defense_setup()
    local env, world = boot_shared_defense_world(setup)
    assert_shared_mock_contracts(world, setup)
    local boot_requires = world.require_stats.total

    -- P220b: stock ScoutCheck transferring 3 living companies with 0 damage must stay HOLD (and stay suppressed),
    -- while OwnedForces and InfantryCompanyCount keep counting all 4 living owned companies.
    env.OffenseManager:Init(1, world.data)
    env.OffenseManager:ScoutCheck()
    confirm(#world.manual_attack == 0)
    world.run_stock_scout_check(3)
    confirm(#world.manual_attack == 3 and #world.ai_companies == 1)
    confirm(#world.data.OwnedForces:GetObjects() == 4)
    confirm(world.game.Get_Object_Attribute_Value(1, 'InfantryCompanyCount') == 4)
    env.V2_BestAI_DefenseTick()
    local after_tick1_requires = world.require_stats.total
    confirm(after_tick1_requires <= boot_requires + 1)
    for _ = 2, 5 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(world.require_stats.total == after_tick1_requires)
    local slot = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(env.V2_BestAI_State.disabled == false and slot.live_ticks == 5)
    confirm(slot.yielded ~= true and slot.losses_per_min == 0)

    -- P220d/P220e: empty SpottedEnemyCompanies + IsInBrush == nil + real French Woods coordinates.
    -- South-bank parked tank at (5311, -2774) must NOT trip tank_threat; advancing Mark IV at (5377, 218) MUST.
    world.add_object(setup.south_tank, 'enemy')
    local ctx = { game = world.game, server = world.server, data = world.data }
    local quiet_tank, quiet_contested = Defense.observe_threat(ctx, setup.fwd_trench)
    confirm(quiet_tank == false and quiet_contested == false)
    world.add_object(setup.assault_tank, 'enemy')
    world.add_object(setup.assault_inf, 'enemy')
    local fwd, rear = Defense.find_threatened_forward_and_rear(ctx)
    confirm(fwd ~= nil and fwd.id == setup.fwd_trench.id)
    confirm(rear ~= nil and rear.id == setup.rear_trench.id)
    local hot_tank, hot_contested, hot_vis = Defense.observe_threat(ctx, fwd)
    confirm(hot_tank == true and hot_contested == true and hot_vis >= 2)

    -- P220d: company moved into ManualAttackCompanies taking HP loss near trench still registers sector loss.
    local transferred = world.manual_attack[1]
    local _, _, prev_hp, prev_alive, prev_sec = Defense.read_company_health_map(world.game, world.data)
    transferred.hp = 0.2
    local _, _, cur_hp, cur_alive, cur_sec = Defense.read_company_health_map(world.game, world.data)
    local sec_loss = Defense.compute_classified_hp_loss(
        prev_hp,
        cur_hp,
        prev_hp,
        cur_alive,
        prev_sec,
        cur_sec,
        prev_alive,
        world.game
    )
    confirm(sec_loss > 2.0)
end

test_personas()
test_defense_reducer()
test_store_validation()
test_live_threat_and_artillery_guards()
test_gradual_peak_hp_loss()
test_full_lifecycle()
test_failure_and_rollback_branches()
test_combat_loss_attrition_and_decay()
test_p220b_quiet_start_holds_60s()
test_flank_sector_threat_and_post_tick28()
test_p220d_log_replay()
test_p220e_real_map_scale_replay()
test_whole_army_watch_and_nearest_segment()
test_trench_segment_facing_and_roles()
test_p220f_wave2_object_damaged_and_wiped_company_replay()
test_non_forced_persona_locks_across_battle()
test_stock_tgwai_replay()
test_missing_hp_callback_and_missing_get_object_by_id_no_fake_losses()
test_engine_contract_p220b_d_e_via_shared_mocks()

local function test_patch07_solo_tank_yield_guard()
    local elastic = Commander.get_persona(CommanderData, 'ELASTIC_COUNTERPUNCHER')
    -- Passive standoff tank with 0 losses & uncontested must NOT trigger YIELD_TO_NEXT_LINE.
    local passive = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 0,
        tank_threat = true,
        forward_contested = false,
        has_prepared_rear = true,
        reserves = 1,
        supply = 200,
        yielded = false,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 0,
    })
    confirm(passive.action == 'HOLD')
    -- Active bleed on another sector releases a locked tank-bait yield immediately.
    local rel_b = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 0,
        tank_threat = true,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 1,
        supply = 200,
        yielded = true,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 10,
        other_sector_bleeding = true,
    })
    confirm(rel_b.action == 'HOLD' and rel_b.reason == 'release_stale_yield')
    -- Quiet 60s decay also releases stale yield even if a parked tank sits outside contest range.
    local rel_t = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 0,
        tank_threat = true,
        forward_contested = false,
        has_prepared_rear = true,
        reserves = 1,
        supply = 200,
        yielded = true,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 60,
    })
    confirm(rel_t.action == 'HOLD' and rel_t.reason == 'release_stale_yield')
end

local function test_patch07_live_rear_killbox_and_other_sector_bleed()
    local env, orders, _, _, objs = boot_live_defense_env({ force_persona = 'ELASTIC_COUNTERPUNCHER' }, 3)
    local flank = { id = 4, owner = 1, kind = 'TRENCH_BASIC', x = 5000, y = 1200 }
    objs.gd.Assets.DefensiveTrenches[#objs.gd.Assets.DefensiveTrenches + 1] = flank
    objs.by_id[flank.id] = flank
    objs.c1.x, objs.c1.y = 0, 1200
    objs.c2.x, objs.c2.y = 0, 400
    local c3 = objs.def_companies[3]
    c3.x, c3.y = 5000, 1200
    -- Settle ticks 1-2 baseline.
    env.V2_BestAI_DefenseTick()
    env.V2_BestAI_DefenseTick()
    -- Heavy pressure on fwd (id=3) triggers YIELD_TO_NEXT_LINE into rear (id=2).
    local tank = { id = 91, owner = 2, kind = 'COMPANY_TANK_BRITISH_M4', x = 0, y = 1400 }
    objs.spotted[1] = tank
    objs.c1.hp = 20
    env.V2_BestAI_DefenseTick()
    local st = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st.yielded == true and st.yielded_trench_id == 3)
    -- Damage taken by defenders inside the staging rear killbox (id=2) must NOT release yield.
    objs.c2.hp = 20
    env.V2_BestAI_DefenseTick()
    st = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st.yielded == true and st.last_action == 'HOLD_REAR_KILLBOX')
    -- Significant loss (>= 1.5 units) on separate third sector flank (id=4) MUST release yield & clear danger.
    c3.hp = 30
    env.V2_BestAI_DefenseTick()
    st = env.V2_BestAI_StoreRoot().slots.enemy_commander.data
    confirm(st.yielded == false and st.last_action == 'HOLD')
    local cleared = false
    for i = 1, #orders.dangerous do
        local d = orders.dangerous[i]
        if d.tr == objs.fwd.id and d.level == 0 then
            cleared = true
            break
        end
    end
    confirm(cleared)
end

local function test_offense_manager_bugfixes()
    -- Bug 2 (OffenseManager.lua:954-970): per-company cheapest-first budgeting, skipping 0 rows.
    local gd_r = {
        AvailableReinforcements = { a = 32 },
        ObjectsToTrack = { a = 'INFANTRY', b = 'INFANTRY', s = 'INFANTRY_STORMTROOPER' },
    }
    confirm(Defense.reinforcements_available(gd_r, 0) == 0)
    confirm(Defense.reinforcements_available(gd_r, 9) == 0)
    confirm(Defense.reinforcements_available(gd_r, 10) == 1)
    confirm(Defense.reinforcements_available(gd_r, 100) == 10)
    confirm(Defense.reinforcements_available(gd_r, 320) == 32)
    gd_r.AvailableReinforcements = { a = 0, b = 32 }
    confirm(Defense.reinforcements_available(gd_r, 10) == 1)
    gd_r.AvailableReinforcements = { s = 5, a = 3 }
    confirm(Defense.reinforcements_available(gd_r, 50) == 4) -- 3 inf (30) + 1 storm (20)

    -- Bug 1 (OffenseManager.lua:463): false-positive rush ({0, 4, 6} sums 0 in stock, 10 real) blocked.
    local function make_director_om(targets, def_count)
        local rushes = 0
        local remaining = def_count
        local gd = {
            IsNotHistorical = true,
            DisableAttack = false,
            CombatIntensity = 2,
            EnemyForces = {
                Count = function()
                    return 0
                end,
            },
            EnemyReinforcementCount = 0,
            HumanPlayer = 2,
            TavEvalMinimumRushScore = 8,
            MinNumberDefenders = 5,
            AvailableReinforcements = {},
            ObjectsToTrack = {},
        }
        local om = {
            Player = 1,
            GameplayData = gd,
            Assets = {
                AttackForce = {
                    Count = function()
                        return 0
                    end,
                },
                RallyForce = {
                    Count = function()
                        return 0
                    end,
                },
                DefensiveCompanies = {
                    Count = function()
                        return remaining
                    end,
                },
            },
            GetPriorityTargets = function()
                return targets
            end,
            ReinforcementsAvailable = function(self, c)
                return Defense.reinforcements_available(self.GameplayData, c)
            end,
            ManualAttack = function()
                rushes = rushes + 1
                remaining = remaining - 1
                return true
            end,
        }
        return om, gd, function()
            return rushes
        end
    end
    local fake_game = {
        Get_Player_Population = function()
            return 24
        end,
        Get_Player_Currency = function()
            return 0
        end,
    }
    -- Bug 1 false-positive ({0, 4, 6} sums 0 in stock, 10 real >= 8): first GetPriorityTargets call averages to 10/3,
    -- suppressing false rush while leaving any second call (line 518) untouched and never mutating caller tables.
    local saw_second_v = nil
    local orig_buggy_director = function(data)
        local om = data.self
        local ts = om:GetPriorityTargets(false, nil, nil, true)
        local total = ts[1].value * #ts
        if total < om.GameplayData.TavEvalMinimumRushScore then
            while om.Assets.DefensiveCompanies:Count() > 0 do
                if not om:ManualAttack({ AnyInfantryCount = 1, Target = ts[1].target }) then
                    break
                end
            end
        end
        local second = om:GetPriorityTargets(false, nil, nil, true)
        saw_second_v = second[1].value
        return 'orig_ran'
    end
    local raw_fp = { { value = 0, target = 1 }, { value = 4, target = 2 }, { value = 6, target = 3 } }
    local om_fp, _, get_fp_rushes = make_director_om(raw_fp, 4)
    local res_fp = Defense.run_director_with_rush_fix(fake_game, { self = om_fp }, orig_buggy_director)
    confirm(res_fp == 'orig_ran' and get_fp_rushes() == 0 and saw_second_v == 0 and raw_fp[1].value == 0)

    -- Bug 1 false-negative ({4, 0, 0} sums 12 in stock, 4 real < 8): averages to 4/3 so stock runs its rush cleanly.
    local om_fn, _, get_fn_rushes =
        make_director_om({ { value = 4, target = 1 }, { value = 0, target = 2 }, { value = 0, target = 3 } }, 3)
    Defense.run_director_with_rush_fix(fake_game, { self = om_fn }, orig_buggy_director)
    confirm(get_fn_rushes() == 3)

    -- Bug 3 (OffenseManager.lua:910-952 + :1556-1570 caveat) on Attack fallback:
    local function make_scout_om(manual_fn)
        local zero = {
            Count = function()
                return 0
            end,
        }
        return {
            ScoutTimer = 0,
            ScoutedTargets = {},
            Assets = { AttackForce = zero, RallyForce = zero, DefensiveCompanies = zero },
            GameplayData = {
                EnemyIsAdvancing = 0,
                ScoutingPermissionMinimumCompanies = 25,
                ManualAttackCompanies = {},
            },
            GetPriorityTargets = function()
                return { { target = 101 }, { target = 102 }, { target = 103 } }
            end,
            ManualAttack = manual_fn,
        }
    end
    -- Case A: ManualAttack returns false -> zero targets marked scouted, FirstScoutingMissionsComplete stays nil.
    local om_s1 = make_scout_om(function()
        return false
    end)
    confirm(Defense.run_fallback_scout_check(om_s1, 25) == 0)
    confirm(next(om_s1.ScoutedTargets) == nil and not om_s1.FirstScoutingMissionsComplete)
    -- Case B (Digger :1556-70 caveat): ManualAttack returns true but adds nothing to ManualAttackCompanies.
    local om_s2 = make_scout_om(function()
        return true
    end)
    confirm(Defense.run_fallback_scout_check(om_s2, 25) == 0)
    confirm(next(om_s2.ScoutedTargets) == nil and not om_s2.FirstScoutingMissionsComplete)
    -- Case C: Genuine dispatch adds to ManualAttackCompanies -> marks target scouted and sets timer.
    local next_cid = 500
    local om_s3 = make_scout_om(function(self, d)
        next_cid = next_cid + 1
        self.GameplayData.ManualAttackCompanies[next_cid] = { Target = d.Target }
        return true
    end)
    confirm(Defense.run_fallback_scout_check(om_s3, 25) == 3)
    confirm(om_s3.ScoutedTargets[101] and om_s3.ScoutedTargets[102] and om_s3.ScoutedTargets[103])
    confirm(om_s3.FirstScoutingMissionsComplete == true and om_s3.ScoutTimer >= 4)

    -- Bug 4 (OffenseManager.lua:1265): deviation target snaps with self.Player (not nil global player).
    local snapped_player = nil
    local dev_game = {
        Get_Map_Playable_Boundary_Coordinates = function()
            return { MinX = -10000, MaxX = 10000, MinY = -10000, MaxY = 10000 }
        end,
        Get_Nearest_Passable_Point = function(p, mode, x, y)
            snapped_player = p
            if p == 'CPU_PLAYER' and mode == 'GroundNormal' then
                return true, x + 250, y - 150
            end
            return nil, x, y
        end,
    }
    local raw_dt = { x = 12000, y = 4000 }
    local orig_gpt = function(_, _, _, _)
        return { raw_dt }, false
    end
    local dev_om = { Player = 'CPU_PLAYER', GetPriorityTargets = orig_gpt }
    local saw_dt = nil
    Defense.run_offense_attack_with_deviation_fix(dev_game, dev_om, { deviation = true }, function(self, _)
        local res = self:GetPriorityTargets(false, 3000, { { x = 12000, y = 4000 } }, false)
        saw_dt = res[1]
        return 'ok'
    end)
    confirm(
        snapped_player == 'CPU_PLAYER' and type(saw_dt) == 'table' and saw_dt.x == 10250 and saw_dt.y == 3850
    )
    confirm(dev_om.GetPriorityTargets == orig_gpt)

    -- Bug 5 (DefenseManager.lua:268/392): prune <=0 classes, preserve temporary-shortage >0, restore on refill.
    local gd_a = {
        AvailableReinforcements = { DEAD = 0, SHORTAGE = 5, READY = 3 },
        Allocations = { PreBattle = { DefensiveUnits = { DEAD = 10, SHORTAGE = 20, READY = 30 } } },
    }
    local backup = {}
    Defense.sync_defensive_allocations(gd_a, backup)
    confirm(gd_a.Allocations.PreBattle.DefensiveUnits.DEAD == nil and backup.DEAD == 10)
    confirm(gd_a.Allocations.PreBattle.DefensiveUnits.SHORTAGE == 20 and backup.SHORTAGE == nil)
    confirm(gd_a.Allocations.PreBattle.DefensiveUnits.READY == 30)
    -- If DEAD is ever refilled (>0), it is restored cleanly.
    gd_a.AvailableReinforcements.DEAD = 2
    Defense.sync_defensive_allocations(gd_a, backup)
    confirm(gd_a.Allocations.PreBattle.DefensiveUnits.DEAD == 10 and backup.DEAD == nil)

    -- Bug 6 (OffenseManager.lua:59-70 & :211-213): MoraleByDifficulty[11] populated from [10] on normal OffenseInit.
    local env_m, _, _, _, objs_m = boot_live_defense_env(nil, 4)
    local om_m = { MoraleByDifficulty = { [10] = 0.4 } }
    env_m.V2_BestAI_OffenseInit(om_m, 1, objs_m.gd)
    confirm(om_m.MoraleByDifficulty[11] == 0.4)
end

local function test_vickers_and_demolition_wire_bugfixes()
    -- Bug 7 / A11 (Trench_Equivalents.lua:190): unsuffixed TRENCH_SPUR_MG_VICKERS fixed from Faction2 to Faction1.
    local eq_pbm = {
        EquivalenceData = {
            Nationalities = { TRENCH_SPUR_MG_VICKERS = 'Faction2', TRENCH_SPUR_MG_GERMAN = 'Faction2' },
        },
    }
    confirm(Defense.fix_vickers_nationality(eq_pbm) == true)
    confirm(eq_pbm.EquivalenceData.Nationalities.TRENCH_SPUR_MG_VICKERS == 'Faction1')
    confirm(eq_pbm.EquivalenceData.Nationalities.TRENCH_SPUR_MG_GERMAN == 'Faction2')
    confirm(Defense.fix_vickers_nationality(eq_pbm) == false)

    -- Bug 8 / A07 (AbilityManager.lua:373-381): DEMOLITION sort includes RAZORWIRE_02 and BARBWIRE_03,
    -- keeps all lower-priority fallbacks behind higher tiers, and skips Dead / 0-HP turrets.
    local hq_obj = { x = 0, y = 0, owner = 'AI', tname = 'HQ' }
    local rw2 = { x = 1000, y = 0, owner = 'HUMAN', tname = 'GRID_PLACE_RAZORWIRE_02', hp = 5 }
    local bw3 = { x = 2000, y = 0, owner = 'HUMAN', tname = 'GRID_PLACE_BARBWIRE_03', hp = 5 }
    local tur_hi = { x = 1500, y = 0, owner = 'HUMAN', tname = 'TURRET_MG_VICKERS', hp = 200 }
    local tur_lo = { x = 1200, y = 0, owner = 'HUMAN', tname = 'TURRET_MG_VICKERS', hp = 80 }
    local tur_zero = { x = 1100, y = 0, owner = 'HUMAN', tname = 'TURRET_MG_VICKERS', hp = 0 }
    local tur_dead = { x = 1300, y = 0, owner = 'HUMAN', tname = 'TURRET_MG_VICKERS', hp = 50, dead = true }
    local demo_game = {
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Is_Object_In_State = function(o, st)
            return st == 'Dead' and o.dead == true
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_Type_Name = function(o)
            return o.tname
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Company_Health = function(o)
            return o.hp
        end,
    }
    local nearby = { bw3 }
    local demo_misc = {
        GetObjectsInRadius = function()
            return nearby
        end,
    }
    local demo_mgr = { GameplayData = { HumanPlayer = 'HUMAN', MyHQTrench = hq_obj } }
    local orig_called = false
    local orig_sort = function()
        orig_called = true
        return {}
    end
    local r_bw3 =
        Defense.sort_demolition_artillery_targets(demo_game, demo_misc, demo_mgr, { bw3 }, 500, orig_sort)
    confirm(#r_bw3 == 1 and r_bw3[1] == bw3 and not orig_called)
    -- Multi-tier: priority 3 razorwire precedes priority 4 barbwire, keeping barbwire as fallback.
    nearby = { bw3, rw2 }
    local r_rw2 =
        Defense.sort_demolition_artillery_targets(demo_game, demo_misc, demo_mgr, { rw2 }, 500, orig_sort)
    confirm(#r_rw2 == 2 and r_rw2[1] == rw2 and r_rw2[2] == bw3)
    -- 0-HP and Dead turrets must not eclipse live lowest-HP turret (or wire when no live turret exists).
    nearby = { bw3, rw2, tur_hi, tur_lo, tur_zero, tur_dead }
    local r_tur =
        Defense.sort_demolition_artillery_targets(demo_game, demo_misc, demo_mgr, { rw2 }, 500, orig_sort)
    confirm(#r_tur == 1 and r_tur[1] == tur_lo)
    nearby = { bw3, rw2, tur_zero, tur_dead }
    local r_zero =
        Defense.sort_demolition_artillery_targets(demo_game, demo_misc, demo_mgr, { rw2 }, 500, orig_sort)
    confirm(#r_zero == 3 and r_zero[2] == rw2 and r_zero[3] == bw3)
end

local function make_stock_ai_allocation()
    local alloc = { BaseAllocations = {}, CurrentAllocations = {} }
    function alloc:SetAllocation(tbl)
        if self.BaseAllocations[tbl] == nil then
            local copy = {}
            for k, v in pairs(tbl) do
                copy[k] = v
            end
            self.BaseAllocations[tbl] = copy
        end
        local cur = {}
        for k, v in pairs(self.BaseAllocations[tbl]) do
            cur[k] = v
        end
        self.CurrentAllocations[tbl] = cur
    end
    function alloc:GetAllocatedItem(tbl)
        if next(tbl) == nil then
            return nil
        end
        local items = {}
        for k, v in pairs(self.CurrentAllocations[tbl]) do
            for _ = 1, v do
                items[#items + 1] = k
            end
        end
        confirm(#items > 0)
        local pick = items[1]
        self.CurrentAllocations[tbl][pick] = self.CurrentAllocations[tbl][pick] - 1
        if #items <= 1 then
            self:SetAllocation(tbl)
        end
        return pick
    end
    return alloc
end

local function test_spawn_defenders_ai_allocation_sync()
    local env, _, _, _, objs = make_live_env(nil)
    local ai_alloc = make_stock_ai_allocation()
    local def_units = { DEAD = 1, READY = 2 }
    objs.gd.AvailableReinforcements = { DEAD = 0, READY = 3 }
    objs.gd.Allocations = { PreBattle = { DefensiveUnits = def_units } }
    ai_alloc:SetAllocation(def_units)
    -- Simulate mid-cycle state where READY already hit 0 in CurrentAllocations and only DEAD remains positive.
    ai_alloc.CurrentAllocations[def_units].READY = 0
    local drawn = {}
    env.DefenseManager.GamePhaseStarted = true
    env.DefenseManager.GameplayData = objs.gd
    env.DefenseManager.AIAllocation = ai_alloc
    env.DefenseManager.SpawnDefenders = function(self, _, _, _)
        drawn[#drawn + 1] =
            self.AIAllocation:GetAllocatedItem(self.GameplayData.Allocations.PreBattle.DefensiveUnits)
        return {}
    end
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    -- Pruning DEAD must drop it from Base+CurrentAllocations and repopulate READY from Base so #items > 0.
    env.DefenseManager:SpawnDefenders(1, nil, nil)
    confirm(drawn[1] == 'READY' and def_units.DEAD == nil)
    confirm(
        ai_alloc.BaseAllocations[def_units].DEAD == nil and ai_alloc.CurrentAllocations[def_units].DEAD == nil
    )
    -- Refilling DEAD restores it across DefensiveUnits, BaseAllocations, and CurrentAllocations.
    objs.gd.AvailableReinforcements.DEAD = 2
    env.DefenseManager:SpawnDefenders(1, nil, nil)
    confirm(def_units.DEAD == 1 and ai_alloc.BaseAllocations[def_units].DEAD == 1)
    confirm(ai_alloc.CurrentAllocations[def_units].DEAD == 1)
end

local function test_offense_fixes_active_wrappers()
    local env, _, _, _, objs = make_live_env(nil)
    local saw = { dir_v1 = nil, dev_x = nil, scout_called = false }
    local raw_ts = { { value = 0, target = 1 }, { value = 4, target = 2 }, { value = 6, target = 3 } }
    local zero_cnt = {
        Count = function(_)
            return 0
        end,
    }
    objs.gd.IsNotHistorical = true
    objs.gd.EnemyForces = zero_cnt
    objs.gd.EnemyReinforcementCount = 0
    objs.gd.HumanPlayer = 2
    objs.gd.MyHQTrench = { id = 1, x = 0, y = 0 }
    objs.gd.EnemyIsAdvancing = 0
    objs.gd.ScoutingPermissionMinimumCompanies = 5
    objs.gd.ManualAttackCompanies = {}
    env.PGGame.Get_Player_Population = function(_)
        return 24
    end
    env.PGGame.Get_Player_Currency = function(_)
        return 0
    end
    env.PGGame.Get_Map_Playable_Boundary_Coordinates = function()
        return { MinX = -10000, MaxX = 10000, MinY = -10000, MaxY = 10000 }
    end
    env.PGGame.Get_Nearest_Passable_Point = function(p, mode, x, y)
        if p == 1 and mode == 'GroundNormal' then
            return true, x + 100, y - 50
        end
        return nil, x, y
    end
    local rw2 = { id = 99, x = 1000, y = 0, owner = 2, type_name = 'GRID_PLACE_RAZORWIRE_02', hp = 5 }
    objs.by_id[99] = rw2
    env.PGGame.Get_Object_Owner_Player = function(o)
        return o.owner
    end
    env.PGGame.Get_Object_Type_Name = function(o)
        return o.type_name
    end
    env.Misc.GetObjectsInRadius = function(_, _)
        return { rw2 }
    end
    env.OffenseManager.Player = 1
    env.OffenseManager.GameplayData = objs.gd
    env.OffenseManager.Assets = { AttackForce = zero_cnt, RallyForce = zero_cnt, DefensiveCompanies = zero_cnt }
    env.OffenseManager.ScoutTimer = 0
    env.OffenseManager.ScoutedTargets = {}
    env.OffenseManager.GetPriorityTargets = function(_, _, _, pos, only_enemy)
        if only_enemy == true then
            return raw_ts
        end
        if type(pos) == 'table' then
            return { { x = 12000, y = 4000 } }, false
        end
        return {}
    end
    env.OffenseManager.ManualAttack = function(_, _)
        return true
    end
    env.OffenseManager.Director = function(data)
        local ts = data.self:GetPriorityTargets(false, nil, nil, true)
        saw.dir_v1 = ts[1].value
        return 'dir_ok'
    end
    env.OffenseManager.Attack = function(self, _)
        local res = self:GetPriorityTargets(false, 3000, { { x = 12000, y = 4000 } }, false)
        saw.dev_x = res[1].x
        return 'atk_ok'
    end
    env.OffenseManager.ScoutCheck = function(_, _)
        saw.scout_called = true
        return 'orig_scout'
    end
    env.AbilityManager.GameplayData = objs.gd
    env.AbilityManager.SortArtilleryTargets = function(_, _, _, _)
        return {}
    end
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    -- Active wrappers: Director rush average, Attack deviation snap, DEMOLITION wire _02, fallback ScoutCheck.
    confirm(env.OffenseManager.Director({ self = env.OffenseManager }) == 'dir_ok')
    confirm(math.abs(saw.dir_v1 - (10 / 3)) < 1e-6 and raw_ts[1].value == 0)
    confirm(env.OffenseManager:Attack({ deviation = true }) == 'atk_ok' and saw.dev_x == 10100)
    local demo = env.AbilityManager:SortArtilleryTargets({ rw2 }, 'DEMOLITION', 500)
    confirm(#demo == 1 and demo[1] == rw2)
    env.V2_BestAI_State.mode = 'attack'
    env.V2_BestAI_State.attack_fallback = true
    env.OffenseManager:ScoutCheck(10)
    confirm(not saw.scout_called and next(env.OffenseManager.ScoutedTargets) == nil)
end

local function test_offense_fixes_wrapper_routing_and_rollback()
    local env, _, _, _, objs = make_live_env(nil)
    local stock_flags = { reinf = false, atk = false, sort = false, scout = false }
    objs.gd.ObjectsToTrack = { INFANTRY = 'INFANTRY' }
    objs.gd.AvailableReinforcements = { INFANTRY = 2 }
    objs.gd.Allocations = { PreBattle = { DefensiveUnits = { INFANTRY = 10 } } }
    env.PreBattleManager.EquivalenceData = { Nationalities = { TRENCH_SPUR_MG_VICKERS = 'Faction2' } }
    local saved_reinf = function(_, _)
        stock_flags.reinf = true
        return 999
    end
    local saved_atk = function(_, _)
        stock_flags.atk = true
        return 'atk'
    end
    local saved_sort = function(_, _, _, _)
        stock_flags.sort = true
        return { 'stock_sort' }
    end
    local saved_scout = function(_, _)
        stock_flags.scout = true
        return 'stock_scout'
    end
    env.OffenseManager.GameplayData = objs.gd
    env.OffenseManager.ReinforcementsAvailable = saved_reinf
    env.OffenseManager.Attack = saved_atk
    env.OffenseManager.ScoutCheck = saved_scout
    env.AbilityManager.SortArtilleryTargets = saved_sort
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    confirm(env.OffenseManager.ReinforcementsAvailable ~= saved_reinf)
    confirm(env.OffenseManager.Attack ~= saved_atk)
    confirm(env.AbilityManager.SortArtilleryTargets ~= saved_sort)
    -- Normal battle: fixed ReinforcementsAvailable + Vickers nationality (A11) on PurchaseTrenches.
    confirm(env.OffenseManager:ReinforcementsAvailable(10) == 1 and not stock_flags.reinf)
    env.PreBattleManager:PurchaseTrenches(1, 100, {})
    confirm(env.PreBattleManager.EquivalenceData.Nationalities.TRENCH_SPUR_MG_VICKERS == 'Faction1')
    -- Non-DEMOLITION SortArtilleryTargets delegates directly to stock.
    local non_demo = env.AbilityManager:SortArtilleryTargets({}, 'SUPPRESSION', 500)
    confirm(stock_flags.sort and non_demo[1] == 'stock_sort')
    -- Historical bypass delegates ReinforcementsAvailable, Attack, and ScoutCheck directly to stock.
    objs.gd.IsNotHistorical = false
    confirm(env.OffenseManager:ReinforcementsAvailable(10) == 999 and stock_flags.reinf)
    confirm(env.OffenseManager:Attack({ deviation = true }) == 'atk' and stock_flags.atk)
    confirm(env.OffenseManager:ScoutCheck(25) == 'stock_scout' and stock_flags.scout)
    -- Rollback restores all wrapped stock functions cleanly.
    env.V2_BestAI_Rollback()
    confirm(env.OffenseManager.ReinforcementsAvailable == saved_reinf)
    confirm(env.OffenseManager.Attack == saved_atk)
    confirm(env.AbilityManager.SortArtilleryTargets == saved_sort)
end

local function make_behavior_move_harness()
    local moves = {}
    local game = {
        Is_Object_Valid = function(o)
            return o ~= nil and o.invalid ~= true
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
    }
    local misc = {
        IsObjectValid = function(o)
            return o ~= nil and o.invalid ~= true
        end,
        IsCompanyInTrench = function(_)
            return false
        end,
        CheckProximity = function(_, _, _)
            return false
        end,
        MoveToAdjustedPosition = function(md)
            moves[#moves + 1] = md
        end,
    }
    return game, misc, moves
end

local function test_a7v_and_retreat_bugfixes()
    -- 1. Stock ATTACK_ALLIES/DEFEND_ALLIES A6V->A7V runtime AttackTargeting patch.
    local gd_a7v = {
        AttackTargeting = {
            COMPANY_TANK_GERMAN_STURMPANZERWAGENA6V = 6,
            COMPANY_TANK_GERMAN_FLAKPANZERA6V = 6,
        },
    }
    confirm(Defense.fix_attack_targeting_a7v(gd_a7v) == true)
    confirm(gd_a7v.AttackTargeting.COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V == 6)
    confirm(gd_a7v.AttackTargeting.COMPANY_TANK_GERMAN_FLAKPANZERA7V == 6)
    confirm(Defense.fix_attack_targeting_a7v(gd_a7v) == false)
    local gd_explicit = {
        AttackTargeting = {
            COMPANY_TANK_GERMAN_STURMPANZERWAGENA6V = 6,
            COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V = 2,
        },
    }
    confirm(Defense.fix_attack_targeting_a7v(gd_explicit) == false)
    confirm(gd_explicit.AttackTargeting.COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V == 2)

    -- 2. CompanyBehaviors.lua:493-496/:522-526 inverted retreat X (both sides + rotated fronts).
    local game, misc, moves = make_behavior_move_harness()
    local fallback_calls = 0
    local orig_danger = function(_, _)
        fallback_calls = fallback_calls + 1
        return false
    end
    -- German East HQ (+10000, 0), tank at (0, 2000), artilleryDamage=2 -> X retreats East (+1000), Y (-500).
    local tank_g = { x = 0, y = 2000 }
    local hq_e = { x = 10000, y = 0 }
    local gd_e =
        { AIPlayer = 1, MyHQTrench = hq_e, CompanyPreviousActions = { [tank_g] = { artilleryDamage = 2 } } }
    local ok_t = Defense.check_for_danger_fixed(
        game,
        misc,
        {},
        { Company = tank_g, CompanyType = 'TANK', GameplayData = gd_e },
        orig_danger
    )
    confirm(ok_t == true and #moves == 1 and moves[1].x == 1000 and moves[1].y == 1500)
    confirm(gd_e.CompanyPreviousActions[tank_g].artilleryDamage == 1 and fallback_calls == 0)

    -- Allied SW rotated HQ (-8000, -8000), infantry at (500, 0) inDangerState (stock string) -> (-500, -1000).
    local inf_a = { x = 500, y = 0 }
    local hq_sw = { x = -8000, y = -8000 }
    local gd_sw = { AIPlayer = 2, MyHQTrench = hq_sw, CompanyPreviousActions = {} }
    local ok_i = Defense.check_for_danger_fixed(
        game,
        misc,
        { inDangerState = 'InGasAttack' },
        { Company = inf_a, CompanyType = 'INFANTRY', GameplayData = gd_sw },
        orig_danger
    )
    confirm(ok_i == true and #moves == 2 and moves[2].x == -500 and moves[2].y == -1000)
    confirm(gd_sw.CompanyPreviousActions[inf_a].isAfraid == true)

    -- Cleared (nil) or false inDangerState on infantry must delegate to stock orig_fn.
    Defense.check_for_danger_fixed(
        game,
        misc,
        { inDangerState = nil },
        { Company = inf_a, CompanyType = 'INFANTRY', GameplayData = gd_sw },
        orig_danger
    )
    Defense.check_for_danger_fixed(
        game,
        misc,
        { inDangerState = false },
        { Company = inf_a, CompanyType = 'INFANTRY', GameplayData = gd_sw },
        orig_danger
    )
    confirm(fallback_calls == 2 and #moves == 2)

    -- Aligned Y (cy == hy) and closer-than-step X/Y must clamp to HQ (never overshoot or march away).
    local rx1, ry1 = Defense.compute_retreat_step(9700, 0, 10000, 0, 1000, 500)
    confirm(rx1 == 10000 and ry1 == 0)
    local rx2, ry2 = Defense.compute_retreat_step(9600, 120, 10000, 0, 1000, 500)
    confirm(rx2 == 10000 and ry2 == 0)
    local rx3, ry3 = Defense.compute_retreat_step(-200, -150, 0, 0, 1000, 500)
    confirm(rx3 == 0 and ry3 == 0)

    -- Uncertain (missing HQ) and non-retreat (artilleryDamage=1 -> 0) delegate cleanly to stock orig_fn.
    local gd_nohq = { AIPlayer = 1, CompanyPreviousActions = { [tank_g] = { artilleryDamage = 3 } } }
    Defense.check_for_danger_fixed(
        game,
        misc,
        {},
        { Company = tank_g, CompanyType = 'TANK', GameplayData = gd_nohq },
        orig_danger
    )
    confirm(fallback_calls == 3 and gd_nohq.CompanyPreviousActions[tank_g].artilleryDamage == 3)
    local gd_low =
        { AIPlayer = 1, MyHQTrench = hq_e, CompanyPreviousActions = { [tank_g] = { artilleryDamage = 1 } } }
    Defense.check_for_danger_fixed(
        game,
        misc,
        {},
        { Company = tank_g, CompanyType = 'TANK', GameplayData = gd_low },
        orig_danger
    )
    confirm(fallback_calls == 4 and gd_low.CompanyPreviousActions[tank_g].artilleryDamage == 1)
end

local function test_tank_patrol_bugfixes()
    -- 3. CompanyBehaviors.lua:1162 tank patrol offset (both sides, N/S, 45 deg rotated, fallback).
    local game, misc, moves = make_behavior_move_harness()
    local ca_fallbacks = 0
    local orig_ca = function(_, _)
        ca_fallbacks = ca_fallbacks + 1
    end
    local tank_g = { x = 0, y = 2000 }
    local inf_a = { x = 500, y = 0 }
    local cp_mid = { x = 0, y = 0, owner = 1 }
    local gd_p_e = {
        AIPlayer = 1,
        MyHQTrench = { x = 10000, y = 0 },
        MyControlPoints = { cp_mid },
        Distance_Capture = 1200,
        Distance_Combat = 500,
    }
    Defense.control_area_enter_fixed(game, misc, {}, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_mid,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = gd_p_e,
    }, orig_ca)
    confirm(#moves == 1 and math.abs(moves[1].x - 1200) < 1e-6 and math.abs(moves[1].y) < 1e-6)

    -- Diagonal 45 deg NE HQ (+7000, +7000): patrol moves (+848.53, +848.53) behind CP toward NE HQ.
    local gd_p_ne = {
        AIPlayer = 1,
        MyHQTrench = { x = 7000, y = 7000 },
        MyControlPoints = { cp_mid },
        Distance_Capture = 1200,
        Distance_Combat = 500,
    }
    Defense.control_area_enter_fixed(game, misc, {}, {
        Company = tank_g,
        CompanyType = 'TANK_LIGHT',
        Trench = nil,
        Target = cp_mid,
        DestinationScatter = { x = 10, y = -20 },
        GameplayData = gd_p_ne,
    }, orig_ca)
    local diag = 1200 / math.sqrt(2)
    confirm(
        #moves == 2 and math.abs(moves[2].x - (diag + 10)) < 1e-3 and math.abs(moves[2].y - (diag - 20)) < 1e-3
    )

    -- Anchor at MyHQTrench falls back to EnemyHQ -> MyHQTrench axis (South HQ -8000 -> moves South).
    local hq_s = { x = 0, y = -8000 }
    local gd_p_s = {
        AIPlayer = 2,
        MyHQTrench = hq_s,
        AttackTargets = { HQTrench = { x = 0, y = 8000 } },
        Distance_Capture = 1000,
    }
    Defense.control_area_enter_fixed(game, misc, {}, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = nil,
        Target = hq_s,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = gd_p_s,
    }, orig_ca)
    confirm(#moves == 3 and math.abs(moves[3].x) < 1e-6 and math.abs(moves[3].y - -9000) < 1e-6)

    -- Infantry and uncertain geometry (no HQ) delegate straight to stock orig_ca.
    Defense.control_area_enter_fixed(
        game,
        misc,
        {},
        { Company = inf_a, CompanyType = 'INFANTRY', Target = cp_mid, GameplayData = gd_p_e },
        orig_ca
    )
    Defense.control_area_enter_fixed(
        game,
        misc,
        {},
        { Company = tank_g, CompanyType = 'TANK', Target = cp_mid, GameplayData = { Distance_Capture = 1000 } },
        orig_ca
    )
    confirm(ca_fallbacks == 2)
end

local function test_tank_patrol_anchor_safety()
    local game, misc, moves = make_behavior_move_harness()
    local ca_fallbacks = 0
    local orig_ca = function(_, _)
        ca_fallbacks = ca_fallbacks + 1
    end
    local tank_g = { x = 0, y = 2000 }
    local cp_mid = { x = 0, y = 0, owner = 1 }
    local cp_captured = { x = -1000, y = 0, owner = 2 }
    local cp_invalid = { x = -500, y = 0, owner = 1, invalid = true }
    local cp_good = { x = 0, y = 2000, owner = 1 }
    -- Stale/captured/invalid memorizedDestination must not park tank forever; recover to next valid owned CP.
    local beh_rec = { memorizedDestination = cp_captured, v2PatrolIdx = 1 }
    local gd_rec = {
        AIPlayer = 1,
        MyHQTrench = { x = 10000, y = 2000 },
        MyControlPoints = { cp_captured, cp_invalid, cp_good },
        Distance_Capture = 1000,
        Distance_Combat = 500,
    }
    Defense.control_area_enter_fixed(game, misc, beh_rec, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_mid,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = gd_rec,
    }, orig_ca)
    confirm(
        #moves == 1
            and beh_rec.memorizedDestination == cp_good
            and beh_rec.v2PatrolIdx == 3
            and math.abs(moves[1].x - 1000) < 1e-6
    )

    -- If no valid owned CP remains, clear stale memorizedDestination so tank is not permanently parked.
    local beh_empty = { memorizedDestination = cp_invalid, v2PatrolIdx = 1 }
    local gd_none = {
        AIPlayer = 1,
        MyHQTrench = { x = 10000, y = 0 },
        MyControlPoints = { cp_captured, cp_invalid },
        Distance_Capture = 1000,
    }
    Defense.control_area_enter_fixed(game, misc, beh_empty, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_mid,
        GameplayData = gd_none,
    }, orig_ca)
    confirm(#moves == 1 and beh_empty.memorizedDestination == nil)

    -- After CheckProximity, next anchor must also pass validity AND current ownership checks.
    local cp_a = { x = 0, y = 0, owner = 1 }
    local cp_b = { x = 0, y = 4000, owner = 1 }
    local beh_prox = { memorizedDestination = cp_a, v2PatrolIdx = 1 }
    local misc_prox = {
        IsObjectValid = misc.IsObjectValid,
        MoveToAdjustedPosition = misc.MoveToAdjustedPosition,
        CheckProximity = function(_, dest, _)
            return dest == cp_a
        end,
    }
    local gd_prox = {
        AIPlayer = 1,
        MyHQTrench = { x = 10000, y = 4000 },
        MyControlPoints = { cp_a, cp_invalid, cp_captured, cp_b },
        Distance_Capture = 1000,
        Distance_Combat = 500,
    }
    Defense.control_area_enter_fixed(game, misc_prox, beh_prox, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_a,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = gd_prox,
    }, orig_ca)
    confirm(
        #moves == 2
            and beh_prox.memorizedDestination == cp_b
            and beh_prox.v2PatrolIdx == 4
            and math.abs(moves[2].x - 1000) < 1e-6
            and math.abs(moves[2].y - 4000) < 1e-6
    )

    -- Geometry fallback (missing HQ) must NOT mutate memorizedDestination or v2PatrolIdx.
    local beh_fb = { memorizedDestination = nil, v2PatrolIdx = 2 }
    Defense.control_area_enter_fixed(game, misc, beh_fb, {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_mid,
        GameplayData = {
            AIPlayer = 1,
            MyControlPoints = { cp_mid },
            Distance_Capture = 1000,
        },
    }, orig_ca)
    confirm(beh_fb.memorizedDestination == nil and beh_fb.v2PatrolIdx == 2 and ca_fallbacks == 1)
end

local function test_tank_patrol_delay_and_trench()
    local cp_a = { x = 0, y = 0, owner = 1 }
    local cp_b = { x = 0, y = 4000, owner = 1 }
    local tank_g = { id = 77 }
    local moves = {}
    local ca_fallbacks = 0
    local in_trench = false
    local game = {
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
    }
    local misc = {
        IsObjectValid = function(o)
            return o ~= nil
        end,
        MoveToAdjustedPosition = function(md)
            moves[#moves + 1] = md
        end,
        IsCompanyInTrench = function(_)
            return in_trench
        end,
    }
    local orig_ca = function(_, _)
        ca_fallbacks = ca_fallbacks + 1
    end
    local gd = {
        AIPlayer = 1,
        IsNotHistorical = true,
        MyHQTrench = { x = 10000, y = 4000 },
        MyControlPoints = { cp_a, cp_b },
        Distance_Capture = 1000,
        Distance_Combat = 500,
    }
    local params = {
        Company = tank_g,
        CompanyType = 'TANK',
        Trench = { id = 1 },
        Target = cp_a,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = gd,
    }
    -- Non-trench tank with DelayTimer = 2 decrements to 1 (skips), then 0 (resumes patrol).
    local beh_delay = { memorizedDestination = nil, v2PatrolIdx = 1, DelayTimer = 2 }
    Defense.control_area_enter_fixed(game, misc, beh_delay, params, orig_ca)
    confirm(#moves == 0 and beh_delay.DelayTimer == 1 and beh_delay.memorizedDestination == nil)
    Defense.control_area_enter_fixed(game, misc, beh_delay, params, orig_ca)
    confirm(
        #moves == 1
            and beh_delay.DelayTimer == 0
            and beh_delay.memorizedDestination == cp_b
            and ca_fallbacks == 0
    )
    -- In-trench company delegates straight to stock without wrapper decrement.
    in_trench = true
    local beh_trench = { memorizedDestination = nil, v2PatrolIdx = 1, DelayTimer = 2 }
    Defense.control_area_enter_fixed(game, misc, beh_trench, params, orig_ca)
    confirm(#moves == 1 and beh_trench.DelayTimer == 2 and ca_fallbacks == 1)
end

local function attach_cb_stubs(env, objs)
    objs.gd.IsNotHistorical = true
    objs.gd.MyHQTrench = { id = 10, x = 10000, y = 0 }
    objs.gd.Distance_Capture = 1000
    local cb_flags = { danger = 0, control = 0 }
    local cb_moves = {}
    env.Misc.MoveToAdjustedPosition = function(md)
        cb_moves[#cb_moves + 1] = md
    end
    env.Misc.IsCompanyInTrench = function(_)
        return false
    end
    local orig_cb_d = function(_, _)
        cb_flags.danger = cb_flags.danger + 1
        return false
    end
    local orig_cb_c = function(_, _)
        cb_flags.control = cb_flags.control + 1
    end
    local ec_tbl = { CheckForDanger = orig_cb_d }
    local ca_tbl = { STATE_IDLE = { ENTER = orig_cb_c } }
    env.CompanyBehaviors = {
        GetEngageCombat = function()
            return ec_tbl
        end,
        GetControlArea = function()
            return ca_tbl
        end,
    }
    return ec_tbl, ca_tbl, orig_cb_d, orig_cb_c, cb_flags, cb_moves
end

local function test_company_behavior_wrappers_and_rollback()
    -- 4. End-to-end V2_BestAI_Tactical hook install, Historical bypass, AttackTargeting patch, rollback.
    local env, _, _, _, objs = make_live_env(nil)
    objs.gd.AttackTargeting = {
        COMPANY_TANK_GERMAN_STURMPANZERWAGENA6V = 6,
        COMPANY_TANK_GERMAN_FLAKPANZERA6V = 6,
    }
    local ec_tbl, ca_tbl, orig_cb_d, orig_cb_c, cb_flags, cb_moves = attach_cb_stubs(env, objs)
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    confirm(
        ec_tbl.CheckForDanger == env.V2_BestAI_CheckForDanger
            and ca_tbl.STATE_IDLE.ENTER == env.V2_BestAI_ControlAreaIdleEnter
    )
    confirm(ec_tbl.CheckForDanger ~= orig_cb_d and ca_tbl.STATE_IDLE.ENTER ~= orig_cb_c)
    env.OffenseManager:Init(1, objs.gd)
    confirm(objs.gd.AttackTargeting.COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V == 6)
    confirm(objs.gd.AttackTargeting.COMPANY_TANK_GERMAN_FLAKPANZERA7V == 6)
    local t_unit = { id = 77, x = 0, y = 1000, owner = 1 }
    local cp_u = { id = 78, x = 0, y = 0, owner = 1 }
    objs.by_id[77] = t_unit
    objs.by_id[78] = cp_u
    ca_tbl.STATE_IDLE.ENTER({}, {
        Company = t_unit,
        CompanyType = 'TANK',
        Trench = nil,
        Target = cp_u,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = objs.gd,
    })
    confirm(#cb_moves == 1 and math.abs(cb_moves[1].x - 1000) < 1e-6 and cb_flags.control == 0)
    -- Historical bypass delegates straight to stock.
    objs.gd.IsNotHistorical = false
    ec_tbl.CheckForDanger({ inDangerState = 'InGasAttack' }, {
        Company = t_unit,
        CompanyType = 'INFANTRY',
        GameplayData = objs.gd,
    })
    ca_tbl.STATE_IDLE.ENTER({}, {
        Company = t_unit,
        CompanyType = 'TANK',
        Target = cp_u,
        GameplayData = objs.gd,
    })
    confirm(cb_flags.danger == 1 and cb_flags.control == 1)
    -- Rollback restores original CompanyBehaviors methods cleanly.
    env.V2_BestAI_Rollback()
    confirm(ec_tbl.CheckForDanger == orig_cb_d and ca_tbl.STATE_IDLE.ENTER == orig_cb_c)

    -- Second fresh VM reload: SaveLoad resolves saved global names onto the new VM's globals.
    local env2, _, _, _, objs2 = make_live_env(nil)
    local _, _, _, _, cb_flags2, cb_moves2 = attach_cb_stubs(env2, objs2)
    load(mod_lua .. 'AI/V2_BestAI_Tactical.lua', env2)
    local restored_danger = env2['V2_BestAI_CheckForDanger']
    local restored_enter = env2['V2_BestAI_ControlAreaIdleEnter']
    confirm(type(restored_danger) == 'function' and type(restored_enter) == 'function')
    local inf2 = { id = 81, x = 0, y = 1000, owner = 1 }
    local tank2 = { id = 83, x = 0, y = 1000, owner = 1 }
    local cp2 = { id = 82, x = 0, y = 0, owner = 1 }
    objs2.by_id[81] = inf2
    objs2.by_id[82] = cp2
    objs2.by_id[83] = tank2
    local ok_d2 = restored_danger({ inDangerState = 'InGasAttack' }, {
        Company = inf2,
        CompanyType = 'INFANTRY',
        GameplayData = objs2.gd,
    })
    restored_enter({}, {
        Company = tank2,
        CompanyType = 'TANK',
        Trench = nil,
        Target = cp2,
        DestinationScatter = { x = 0, y = 0 },
        GameplayData = objs2.gd,
    })
    confirm(ok_d2 == true and #cb_moves2 == 2 and cb_moves2[1].x == 1000 and cb_moves2[1].y == 0)
    confirm(math.abs(cb_moves2[2].x - 1000) < 1e-6 and cb_flags2.danger == 0 and cb_flags2.control == 0)
end

test_patch07_solo_tank_yield_guard()
test_patch07_live_rear_killbox_and_other_sector_bleed()
test_offense_manager_bugfixes()
test_vickers_and_demolition_wire_bugfixes()
test_spawn_defenders_ai_allocation_sync()
test_offense_fixes_active_wrappers()
test_offense_fixes_wrapper_routing_and_rollback()
test_a7v_and_retreat_bugfixes()
test_tank_patrol_bugfixes()
test_tank_patrol_anchor_safety()
test_tank_patrol_delay_and_trench()
test_company_behavior_wrappers_and_rollback()
print('test_enemy_commander: PASS')
