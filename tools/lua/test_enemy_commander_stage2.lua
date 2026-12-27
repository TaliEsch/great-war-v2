-- Stage 2 Enemy Commander offline test suite: passiveness fixes, fog-honest attack
-- planner, exact XML fire-support economy & persona margin, and Early/Mid/Late eras.

local fixture, check = dofile('tools/lua/harness.lua')
local Mocks = dofile('tools/lua/engine_mocks.lua')
local root_lua = (arg[1] and arg[1] ~= '') and arg[1] or 'mod/Data/luaversions/current/lua/'
local load_mod, make_env = fixture((arg[2] or ''):match('.+'))

if arg[3] == 'front' then
    local function front_field(field, fallback)
        return function(o)
            return type(o) == 'table' and o[field] or fallback
        end
    end
    local function run_front_mode(offensive)
        local env = make_env()
        local stock_loaded = false
        local cp = { id = 9001, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6000, owner = 2 }
        local co = { id = 7001, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 1000, hp = 1.0, owner = 1 }
        env.PGGame = {
            Get_Is_Campaign = function()
                return true
            end,
            Is_Object_Valid = function(o)
                return type(o) == 'table'
            end,
            Get_Object_ID = front_field('id', nil),
            Get_Object_X = front_field('x', 0),
            Get_Object_Y = front_field('y', 0),
            Get_Object_Type_Name = front_field('kind', ''),
            Get_Object_Owner_Player = front_field('owner', nil),
            Is_Object_In_State = function()
                return false
            end,
            Get_Company_Health = front_field('hp', 1.0),
            Get_Player_Currency = function()
                return 400
            end,
            Get_Player_Supply = function()
                return 400
            end,
            Create_ObjectSet = function()
                return {}
            end,
            Collect_Player_Objects = function(set, player)
                set[1] = player == 1 and co or cp
            end,
            ObjectSet_Values = function(set)
                local i = 0
                return function()
                    i = i + 1
                    return set[i]
                end
            end,
        }
        Mocks.attach_timer_api(env.PGGame)
        env.PGServer = {
            Can_See_Position = function()
                return true
            end,
            Get_Current_Front_Battle_Count = function()
                return 1
            end,
            Order_Company_With_Target_Position = function()
                return true
            end,
        }
        env.Misc = {}
        env.AIData = {
            AIPlayer = 1,
            HumanPlayer = 2,
            GamePhase = 'GAME_PHASE_TACTICAL_BATTLE',
            OffensiveMode = offensive,
            Assets = {
                DefensiveCompanies = {
                    GetObjects = function()
                        return { co }
                    end,
                },
                OffensiveCompanies = {
                    GetObjects = function()
                        return { co }
                    end,
                },
            },
            AttackTargets = { Targets = { cp } },
            AllMyArtillery = {},
        }
        env.InitializeAI = function() end
        env.LoadGameplayData = function()
            stock_loaded = true
        end
        env.PreBattleManager = {
            PurchaseTrenches = function()
                return 0
            end,
            Supplement = function()
                return 50
            end,
        }
        env.OffenseManager = {
            Init = function(_, _, _) end,
            Director = function() end,
            ScoutCheck = function() end,
            CoordinateAttackers = function() end,
        }
        env.DefenseManager = {
            AllocateDefenses = function() end,
            AllocateTrenches = function() end,
        }
        env.AbilityManager = {
            LaunchAirMission = function() end,
            RequestArtillery = function() end,
        }
        env.require = function(name)
            check(not string.find(name, 'V2_TEST', 1, true), 'unexpected TEST dependency: ' .. tostring(name))
            if name == 'AI.TGWAI' then
                stock_loaded = true
                return true
            end
            return load_mod(root_lua .. string.gsub(name, '%.', '/') .. '.lua', env)
        end
        load_mod(root_lua .. 'AI/V2_BestAI_Tactical.lua', env)
        check(stock_loaded == true)
        check(type(env.V2_BestAI_State) == 'table' and env.V2_BestAI_State.disabled == false)
        local root = env.V2_BestAI_StoreRoot()
        check(type(root) == 'table' and type(root.slots) == 'table')
        check(root.slots.enemy_commander ~= nil and root.slots.enemy_commander.disabled ~= true)
        check(root.slots.enemy_commander_attack ~= nil and root.slots.enemy_commander_attack.disabled ~= true)
        env.OffenseManager:Init(1, env.AIData)
        check(env.V2_BestAI_State.mode == (offensive and 'attack' or 'defend'))
        env.V2_BestAI_DefenseTick()
        check(env.V2_BestAI_State.disabled == false)
        check(env.V2_BestAI_State.attack_fallback ~= true)
        check(root.slots.enemy_commander_attack.disabled ~= true)
    end
    run_front_mode(false)
    run_front_mode(true)
    print('Tactical AI front: witness-free extracted boot and defend/attack tick (offline)')
    return
end

local function load_pure(rel_path)
    return load_mod(root_lua .. rel_path, make_env())
end

local Core = load_pure('V2/Core.lua')
local Store = load_pure('V2/Store.lua')
local Util = load_pure('V2/Util.lua')
local AttackData = load_pure('V2/Mechanics/enemy_commander_attackData.lua')
local AttackRule = load_pure('V2/Mechanics/enemy_commander_attack.lua')
local CommanderData = load_pure('V2/Mechanics/enemy_commanderData.lua')
local Commander = load_pure('V2/Mechanics/enemy_commander.lua')
local Defense = load_pure('AI/V2_Strategies/V2_AI_Defense.lua')
local AttackAdapter = load_pure('AI/V2_Strategies/V2_AI_Attack.lua')
local confirm = check

local function make_runtime()
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 ai2 ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 2,
            max_round = 100,
        },
        core = Core,
        store = Store,
        util = Util,
        log = { result = function() end, candidate = function() end, ignored = function() end },
        modules = { { rule = AttackRule, data = AttackData } },
    }
end

local function test_stock_passiveness_bug_fixes()
    -- 1. Zero DefenseAmbushDelay + clear Skirmish CeaseFire/Surrender (preserve Campaign/Historical/Tutorial).
    local gd_skirm = { DefenseAmbushDelay = 42, CeaseFire = true, Surrender = false, IsNotHistorical = true }
    local fix1 = AttackAdapter.sanitize_passive_flags(gd_skirm, false)
    confirm(fix1.ambush_zeroed and fix1.ceasefire_cleared)
    confirm(gd_skirm.DefenseAmbushDelay == 0 and gd_skirm.CeaseFire == false)

    local gd_camp = { DefenseAmbushDelay = 31, CeaseFire = true, Surrender = false }
    local fix2 = AttackAdapter.sanitize_passive_flags(gd_camp, true)
    confirm(fix2.ambush_zeroed and not fix2.ceasefire_cleared and gd_camp.CeaseFire == true)

    local gd_hist = { DefenseAmbushDelay = 31, CeaseFire = true, IsNotHistorical = false }
    local fix3 = AttackAdapter.sanitize_passive_flags(gd_hist, false)
    confirm(not fix3.ambush_zeroed and gd_hist.DefenseAmbushDelay == 31 and gd_hist.CeaseFire == true)

    -- 2. 1-by-1 rush loop typo fixed (sums ALL targets, not targets[1]*#targets; blocks < min_wave).
    local targets = { { value = 1 }, { value = 9 }, { value = 10 } }
    local total, ok_big = AttackRule.evaluate_coordinated_rush(targets, 4, 3)
    local _, ok_trickle = AttackRule.evaluate_coordinated_rush(targets, 1, 3)
    confirm(total == 20 and ok_big == true and ok_trickle == false)

    -- 3. OffenseUpdate/AllocateToTrenches race: unallocated STATE_SPAWN reserves stay protected.
    local c_spawn = { id = 2814, State = 'STATE_SPAWN' }
    local c_alloc = { id = 2815, State = 'STATE_SPAWN' }
    local c_ready = { id = 2816, State = 'STATE_DEFEND' }
    local filtered = AttackRule.filter_unallocated_spawns({ c_spawn, c_alloc, c_ready }, { [2815] = true })
    confirm(#filtered == 2 and filtered[1].id == 2815 and filtered[2].id == 2816)
end

local function test_threat_based_hq_rebalance()
    -- 4. Dead ADJUST_DEFENSE replaced + Threat-Based HQ Defence (0 idle HQ guards, strict cap 2).
    local rel = AttackRule.select_reactive_rebalance(AttackData, {
        hq_garrison = 2,
        hq_threatened = false,
        front_screens_approaches = true,
        threatened_sector = 'S_LEFT',
    })
    confirm(rel.action == 'RELEASE_HQ_GUARD' and rel.count == 2 and rel.target_sector == 'S_LEFT')

    local fwd_int = AttackRule.select_reactive_rebalance(AttackData, {
        hq_garrison = 0,
        hq_threatened = true,
        can_intercept_forward = true,
        intercept_sector = 'S_BRIDGE',
        available_reserves = 3,
    })
    confirm(fwd_int.action == 'INTERCEPT_FORWARD' and fwd_int.target_sector == 'S_BRIDGE')

    local scram = AttackRule.select_reactive_rebalance(AttackData, {
        hq_garrison = 1,
        hq_threatened = true,
        can_intercept_forward = false,
        available_reserves = 4,
    })
    confirm(scram.action == 'SCRAMBLE_HQ' and scram.count == 1)

    local capped = AttackRule.select_reactive_rebalance(AttackData, {
        hq_garrison = 2,
        hq_threatened = true,
        can_intercept_forward = false,
        available_reserves = 4,
    })
    confirm(capped.action == 'HOLD_HQ_CAP' and capped.count == 0)
end

local function test_fog_honest_works_recon_and_prep_fire()
    -- Fog ON: hidden enemy company and hidden Turret_* are strictly excluded;
    -- StartsPreviouslyRevealed works (spurs, firing trench, wire) are readable & drive recon + prep fire.
    local objects = {
        { id = 501, type_name = 'COMPANY_INF_BRITISH_00', x = 500, y = 4800, visible = false },
        { id = 502, type_name = 'Turret_MG_German', x = 520, y = 4900, visible = false },
        { id = 503, type_name = 'Trench_Spur_MG_German', x = 500, y = 5000, visible = false },
        { id = 504, type_name = 'Trench_Spur_Mortar_German', x = 600, y = 5200, visible = false },
        { id = 505, type_name = 'Firing_Trench_Basic', x = 500, y = 5000, visible = false },
        { id = 506, type_name = 'Grid_Place_Barbwire_00', x = 500, y = 4600, visible = false },
    }
    local works, spotted = AttackRule.filter_fog_legal(objects)
    confirm(#works == 4 and #spotted == 0)
    for i = 1, #works do
        confirm(works[i].id ~= 501 and works[i].id ~= 502)
    end

    local axis = AttackRule.plan_axis(AttackData, works, 500, 0)
    confirm(axis ~= nil and axis.id == 505)

    -- Directed recon targets revealed MG spur on axis first (never hidden company 501!).
    local recon_tgt, recon_asset =
        AttackRule.select_recon_target(AttackData, works, axis, AttackData.eras.mid, { recon_air_ready = true })
    confirm(recon_tgt ~= nil and recon_tgt.id == 503 and recon_asset == 'recon_aircraft')

    -- Prep fire prioritizes revealed MG spur (503) first, then mortar spur (504), then trench (505), then wire (506).
    local p1 = AttackRule.select_prep_target(AttackData, works, spotted, axis)
    confirm(p1 ~= nil and p1.id == 503)
    works[1].suppressed = true
    local p2 = AttackRule.select_prep_target(AttackData, works, spotted, axis)
    confirm(p2 ~= nil and p2.id == 504)
    works[2].suppressed = true
    local p3 = AttackRule.select_prep_target(AttackData, works, spotted, axis)
    confirm(p3 ~= nil and p3.id == 505)
    works[3].suppressed = true
    local p4 = AttackRule.select_prep_target(AttackData, works, spotted, axis)
    confirm(p4 ~= nil and p4.id == 506)
end

local function make_timing_targets()
    return { id = 601, kind = 'SPUR_MG', x = 0, y = 8000 }, {
        id = 602,
        kind = 'SPUR_MG_CONCRETE',
        x = 0,
        y = 8000,
    }, { id = 603, kind = 'FIRING_TRENCH', x = 0, y = 8000 }
end

local function test_timing_and_supply_economy()
    -- Stock XML check: Light Suppression = 6 Sup / 10s CD / 2s delay; Heavy Area = 8 Sup / 60s CD / 3s delay.
    local light = AttackData.fire_support.light_suppress
    local heavy = AttackData.fire_support.heavy_area
    confirm(light.cost == 6 and light.cooldown_s == 10.0 and light.delay_s == 2.0)
    confirm(heavy.cost == 8 and heavy.cooldown_s == 60.0 and heavy.delay_s == 3.0)

    local open_mg, conc_mg = make_timing_targets()

    -- Timing: MG range = 4000, infantry speed = 200 u/s.
    -- At y=1000 (dist=7000 -> 3000 outside range -> ETA=15s): TOO EARLY, must NOT waste suppression minutes early!
    local early_ok, eta_early = AttackRule.check_barrage_timing(AttackData, 0, 1000, open_mg, light)
    confirm(not early_ok and eta_early == 15.0)
    -- At y=2800 (dist=5200 -> 1200 outside range -> ETA=6s, delay=2s -> impact 4s before range entry): FIRE!
    local win_ok, eta_win, lead_win = AttackRule.check_barrage_timing(AttackData, 0, 2800, open_mg, light)
    confirm(win_ok and eta_win == 6.0 and lead_win == 4.0)

    -- Active-engagement fire: troops already inside engagement range (eta=0) STILL get heavy/smoke/siege support!
    local active_heavy, eta_zero = AttackRule.check_barrage_timing(AttackData, 0, 5000, conc_mg, heavy)
    local active_siege =
        AttackRule.check_barrage_timing(AttackData, 0, 5000, conc_mg, AttackData.fire_support.siege)
    confirm(active_heavy and eta_zero == 0 and active_siege)
end

local function test_supply_economy_and_era_gates()
    local open_mg, conc_mg, trench = make_timing_targets()

    -- Era gates: siege requires Mid/Late (has_siege); bombers require Late (has_bombers);
    -- 300-Supply bomber_offense NEVER beats 6-Supply light_suppress for pinning even with plentiful Supply.
    local early_siege =
        AttackRule.select_fire_support(AttackData, conc_mg, AttackData.eras.early, 800, { siege_ready = true })
    confirm(early_siege == nil)
    local mid_bomber =
        AttackRule.select_fire_support(AttackData, conc_mg, AttackData.eras.mid, 800, { bomber_ready = true })
    confirm(mid_bomber == nil)
    local pin_elastic = AttackRule.select_fire_support(
        AttackData,
        trench,
        AttackData.eras.late,
        800,
        { light_ready = true, bomber_ready = true },
        'ELASTIC_COUNTERPUNCHER'
    )
    confirm(pin_elastic ~= nil and pin_elastic.id == 'light_suppress')

    -- Supply economy: open MG spur with both Light & Heavy ready -> picks cheaper Light (6 Sup, 10s CD)!
    local s_open = AttackRule.select_fire_support(
        AttackData,
        open_mg,
        AttackData.eras.early,
        200,
        { light_ready = true, heavy_ready = true }
    )
    confirm(s_open ~= nil and s_open.id == 'light_suppress')

    -- Concrete MG spur (600 HP Armor_Concrete) needs destruction -> picks Heavy Area (8 Sup, 10 spur dmg)!
    local s_conc = AttackRule.select_fire_support(
        AttackData,
        conc_mg,
        AttackData.eras.late,
        200,
        { light_ready = true, heavy_ready = true, smoke_ready = true }
    )
    confirm(s_conc ~= nil and s_conc.id == 'heavy_area')

    -- Concrete MG with Heavy on cooldown in Late War -> falls back to Smoke (10 Sup, 60s cloud)!
    local s_smoke = AttackRule.select_fire_support(
        AttackData,
        conc_mg,
        AttackData.eras.late,
        200,
        { light_ready = true, heavy_ready = false, smoke_ready = true }
    )
    confirm(s_smoke ~= nil and s_smoke.id == 'smoke')

    -- Heavy only used for open trench pinning when Light unavailable AND Supply plentiful (>= 450).
    local s_tight = AttackRule.select_fire_support(
        AttackData,
        trench,
        AttackData.eras.early,
        150,
        { light_ready = false, heavy_ready = true }
    )
    confirm(s_tight == nil)
    local s_plenty = AttackRule.select_fire_support(
        AttackData,
        trench,
        AttackData.eras.early,
        500,
        { light_ready = false, heavy_ready = true }
    )
    confirm(s_plenty ~= nil and s_plenty.id == 'heavy_area')

    -- Advancing infantry on firing trench in Mid/Late War -> Rolling Barrage (14 Sup) paced to advance.
    local s_roll = AttackRule.select_fire_support(
        AttackData,
        trench,
        AttackData.eras.mid,
        250,
        { light_ready = true, rolling_ready = true, wave_advancing = true }
    )
    confirm(s_roll ~= nil and s_roll.id == 'rolling')
end

local function dispatch_attack_tick(rt, root, era_id, wave_y, objs, assets)
    Core.dispatch(rt, root, {
        kind = 'ai_attack_tick',
        round = 0,
        payload = {
            era = era_id,
            hq_x = 0,
            hq_y = 0,
            wave_x = 0,
            wave_y = wave_y,
            supply = 200,
            ready_infantry = 4,
            ready_tanks = era_id == 'early' and 0 or 2,
            enemy_objects = objs,
            assets = assets,
        },
    })
    return root.slots.enemy_commander_attack.data
end

local function run_era_attack_sequence(era_id, expect_recon, expect_wave, assets)
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local objs = {
        { id = 701, type_name = 'COMPANY_INF_GERMAN_00', x = 0, y = 8000, visible = false },
        { id = 702, type_name = 'Trench_Spur_MG_German', x = 0, y = 8000, visible = false },
        { id = 703, type_name = 'Firing_Trench_Basic', x = 0, y = 8000, visible = false },
    }
    -- Tick 1: directed recon onto revealed MG spur 702 (never hidden company 701).
    local st1 = dispatch_attack_tick(rt, root, era_id, 1000, objs, assets)
    confirm(st1.last_order == 'RECON' and st1.last_support == expect_recon and st1.last_target_id == 702)

    -- Tick 2: recon done, wave still outside firing range -> starts advancing wave (does NOT shell minutes early).
    objs[2].scouted = true
    objs[3].scouted = true
    local st2 = dispatch_attack_tick(rt, root, era_id, 1000, objs, assets)
    confirm(st2.last_order == 'ADVANCE_WAVE' and st2.last_support == expect_wave)

    -- Tick 3: advancing wave reaches y=2800 (ETA 6s to 4000-range MG) -> fires timed Light Suppression!
    local st3 = dispatch_attack_tick(rt, root, era_id, 2800, objs, assets)
    confirm(
        st3.last_order == 'FIRE_SUPPORT' and st3.last_support == 'light_suppress' and st3.last_target_id == 702
    )

    -- Tick 4: MG spur and trench suppressed, wave still outside close contact (y=6000, d=2000 > 650) -> CLOSING_WAVE.
    objs[2].suppressed = true
    objs[3].suppressed = true
    local st4_close = dispatch_attack_tick(rt, root, era_id, 6000, objs, assets)
    confirm(st4_close.phase == 'CLOSING' and st4_close.last_order == 'CLOSING_WAVE')

    -- Tick 5: wave reaches close contact with firing trench (y=7400, d=600 <= 650) -> WAVE_ARRIVED!
    local st5 = dispatch_attack_tick(rt, root, era_id, 7400, objs, assets)
    confirm(st5.phase == 'ASSAULT' and st5.last_order == 'WAVE_ARRIVED' and st5.wave_arrived == true)

    -- Tick 6: axis sector works destroyed -> resets wave/recon for next target cleanly.
    objs[2].destroyed = true
    objs[3].destroyed = true
    objs[#objs + 1] = { id = 704, type_name = 'Firing_Trench_Basic', x = 0, y = 10000, visible = false }
    local st6 = dispatch_attack_tick(rt, root, era_id, 6000, objs, assets)
    confirm(st6.axis_id == 704 and st6.wave_launched == false and st6.recon_done == false)
end

local function test_three_era_matrix()
    -- Early War (1914-15): 0 tanks, 0 air, 0 gas, 0 rolling, 0 smoke ->
    -- scout_infantry + infantry_wave + light_suppress.
    run_era_attack_sequence(
        'early',
        'scout_infantry',
        'infantry_wave',
        { light_ready = true, heavy_ready = true }
    )
    -- Mid War (1916): fighters/recon + first tanks + rolling -> recon_aircraft + combined_arms + light_suppress.
    run_era_attack_sequence(
        'mid',
        'recon_aircraft',
        'combined_arms',
        { light_ready = true, heavy_ready = true, recon_air_ready = true, rolling_ready = true }
    )
    -- Late War (1917-18): full combined arms -> recon_aircraft + combined_arms + light_suppress.
    run_era_attack_sequence(
        'late',
        'recon_aircraft',
        'combined_arms',
        { light_ready = true, heavy_ready = true, recon_air_ready = true, smoke_ready = true }
    )

    -- Stage 1 Defence in Early War (0 tanks): infantry losses + contest still
    -- yield cleanly with zero hang on trigger_tank!
    local elastic = Commander.get_persona(CommanderData, 'ELASTIC_COUNTERPUNCHER')
    confirm(elastic ~= nil)
    local d_early = Commander.decide_defense(CommanderData, elastic, {
        losses_per_min = 2.4,
        tank_threat = false,
        forward_contested = true,
        has_prepared_rear = true,
        reserves = 2,
        supply = 200,
        yielded = false,
        arty_ready = true,
        arty_prep_done = false,
        elapsed_since_yield = 0,
    })
    confirm(d_early.action == 'YIELD_TO_NEXT_LINE' and d_early.reason == 'loss_pressure_yield')
end

local function test_live_adapter_fog_gate_and_execution()
    local hidden_inf = { id = 801, owner = 2, type_name = 'COMPANY_INF_BRITISH_00', x = 100, y = 4000 }
    local revealed_spur = { id = 802, owner = 2, type_name = 'Trench_Spur_MG_German', x = 100, y = 4200 }
    local seen_tank = { id = 803, owner = 2, type_name = 'COMPANY_TANK_BRITISH_M4', x = 100, y = 3900 }
    local brush_inf =
        { id = 804, owner = 2, type_name = 'COMPANY_INF_BRITISH_00', x = 100, y = 3800, brush = true }
    local dead_spur =
        { id = 805, owner = 2, type_name = 'Trench_Spur_MG_German', x = 100, y = 4100, dead = true }
    local own_inf = { id = 806, owner = 1, type_name = 'COMPANY_INF_GERMAN_00', x = 100, y = 3700 }
    local all = { hidden_inf, revealed_spur, seen_tank, brush_inf, dead_spur, own_inf }
    local game = {
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Get_Object_ID = function(o)
            return o.id
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Object_Type_Name = function(o)
            return o.type_name
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Collect_Player_Objects = function(set, player)
            confirm(type(set) == 'table' and player == 2)
            for i = 1, #all do
                set[i] = all[i]
            end
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
        Is_Object_In_State = function(obj, st)
            if type(obj) == 'table' then
                if st == 'IsInBrush' then
                    return obj.brush == true
                elseif st == 'Dead' then
                    return obj.dead == true
                end
            end
            return st == 'TECH_MECH_GasShells'
        end,
    }
    local fired, moved, air_missions = {}, {}, {}
    local server = {
        Can_See_Position = function(_, _, y)
            return y < 4000
        end,
        Can_Ability_Target_Position = function()
            return true
        end,
        Use_Ability_Item_With_Target_Position = function(b, ab, x, y)
            fired[#fired + 1] = { b = b, ab = ab, x = x, y = y }
            return true
        end,
        Order_Company_With_Target_Position = function(c, act, x, y)
            moved[#moved + 1] = { c = c, act = act, x = x, y = y }
            return true
        end,
    }
    local air_should_succeed = false
    local ability_mgr = {
        LaunchAirMission = function(_, pos, mission)
            air_missions[#air_missions + 1] = { x = pos.x, y = pos.y, mission = mission }
            if air_should_succeed then
                return { id = 999 }, {}
            end
            return nil, { [0] = 'Not enough supply.' }
        end,
    }
    local def_list = {
        GetList = function()
            return { { gameReference = own_inf, id = 701 } }
        end,
    }
    local ctx = {
        game = game,
        server = server,
        defense = Defense,
        ability_mgr = ability_mgr,
        attack_rule = AttackRule,
        data = {
            AIPlayer = 1,
            HumanPlayer = 2,
            PlayerFaction = 'Faction2',
            Assets = { DefensiveCompanies = def_list },
        },
    }
    local snap = AttackAdapter.collect_enemy_snapshot(ctx)
    -- Revealed live spur (802), visible tank (803), and dead spur (805, marked destroyed=true);
    -- hidden inf (801), brush inf (804), and own company (806) are strictly excluded; zero userdata handles!
    confirm(
        #snap == 3
            and snap[1].id == 802
            and snap[2].id == 803
            and snap[3].id == 805
            and snap[3].destroyed == true
    )
    for i = 1, #snap do
        confirm(snap[i].ref == nil)
    end
    -- End-to-end plain-state proof: snapshot feeds directly into V2/Core.dispatch without copy errors!
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local st = dispatch_attack_tick(rt, root, 'mid', 1000, snap, { light_ready = true, recon_air_ready = true })
    confirm(st.last_order == 'RECON' and st.last_target_id == 802)

    confirm(AttackAdapter.detect_era(game, 1) == 'mid')
    -- Stock LaunchAirMission returns (objOrNil, fail_reason), never boolean true; mission names are faction-specific.
    confirm(not AttackAdapter.execute_recon(ctx, snap[1], 'recon_aircraft', nil))
    air_should_succeed = true
    confirm(AttackAdapter.execute_recon(ctx, snap[1], 'recon_aircraft', nil))
    confirm(air_missions[2].mission == 'COMPANY_AIRCRAFT_GERMAN_RECON')
    -- Bomber fire support routes through LaunchAirMission with stock faction reinforcement name.
    confirm(AttackAdapter.execute_fire_support(ctx, nil, AttackData.fire_support.bomber_offense, snap[1]))
    confirm(#air_missions == 3 and air_missions[3].mission == 'COMPANY_AIRCRAFT_GERMAN_BOMBING_RUN')
    -- Friendly-fire clearance (350u) unwraps stock ObjectList (GetList) and blocks artillery on own_inf at (100, 3700).
    confirm(
        not AttackAdapter.execute_fire_support(
            ctx,
            'bat1',
            AttackData.fire_support.light_suppress,
            { x = 100, y = 3800 }
        )
    )
    confirm(AttackAdapter.execute_fire_support(ctx, 'bat1', AttackData.fire_support.light_suppress, snap[1]))
    confirm(#fired == 1 and fired[1].x == 100 and fired[1].y == 4200)
    confirm(AttackAdapter.execute_wave(ctx, { 'c1', 'c2' }, snap[1], 3, 6) == 0)
    confirm(AttackAdapter.execute_wave(ctx, { 'c1', 'c2', 'c3', 'c4' }, snap[1], 3, 6) == 4 and #moved == 4)
end

local function test_live_attack_assets_air_balloon_heavy_and_siege()
    local heavy_bat = { id = 31, kind = 'TRENCH_ARTY_CUSTOM_00' }
    local spawner = { id = 32, kind = 'GERMAN_SPAWN_OBJECT' }
    local balloon = { id = 41, kind = 'STRUCTURE_OBSERVATION_BALLOON_CP' }
    local states = { TECH_MECH_AdvArtillery_1 = true }
    local wings = 2
    local game = {
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Get_Object_Type_Name = function(o)
            return o and o.kind
        end,
        Get_Player_Currency = function()
            return 350
        end,
        Get_Object_Attribute_Value = function(_, attr)
            return attr == 'AircraftWingGermanCount' and wings or 0
        end,
        Is_Object_In_State = function(o, st)
            return o == 1 and states[st] == true
        end,
    }
    local ability_mgr = {
        MyBalloonObjects = { balloon },
        adjusted = 0,
        AdjustBalloons = function(self)
            self.adjusted = self.adjusted + 1
            return true
        end,
    }
    local gd = {
        AIPlayer = 1,
        Currency_AirSupportMinimum = 300,
        AllMyArtillery = { heavy_bat },
        Assets = { ARTILLERY_HEAVY = { heavy_bat } },
        MyBalloonObjects = { balloon },
    }
    -- Without SpawnObject, Siege must stay false (never bound to field/howitzer batteries);
    -- unresearched tech abilities (gas/airburst/bomber) stay false even with batteries & wings present.
    local no_spawn_flags, no_spawn_bats =
        AttackAdapter.collect_attack_assets(game, gd, false, Defense, ability_mgr)
    confirm(no_spawn_flags.heavy_ready and no_spawn_bats.heavy == heavy_bat)
    confirm(not no_spawn_flags.siege_ready and no_spawn_bats.siege == nil)
    confirm(
        not no_spawn_flags.gas_ready and not no_spawn_flags.airburst_ready and not no_spawn_flags.bomber_ready
    )
    confirm(no_spawn_flags.recon_air_ready and no_spawn_flags.balloon_ready)

    -- With stock SpawnObject + researched tech states, Siege binds to SpawnObject and tech abilities enable.
    gd.SpawnObject = spawner
    states.TECH_MECH_GasShells = true
    states.TECH_MECH_TimedExplShells = true
    states.TECH_AIRSUP_FlightTech_2 = true
    local flags, bats = AttackAdapter.collect_attack_assets(game, gd, false, Defense, ability_mgr)
    confirm(flags.siege_ready and bats.siege == spawner)
    confirm(flags.gas_ready and flags.airburst_ready and flags.bomber_ready)
    confirm(AttackAdapter.resolve_air_mission(game, gd, 'RECON') == 'COMPANY_AIRCRAFT_GERMAN_RECON')

    -- Stock weather lockouts: Rain blocks aircraft (keeps balloons); Heavy Fog blocks aircraft AND balloons.
    states.TacticalRainAircraftLockout = true
    local rain_flags = AttackAdapter.collect_attack_assets(game, gd, false, Defense, ability_mgr)
    confirm(not rain_flags.recon_air_ready and not rain_flags.bomber_ready and rain_flags.balloon_ready)
    states.TacticalRainAircraftLockout = nil
    states.TacticalHeavyFogLockout = true
    local fog_flags = AttackAdapter.collect_attack_assets(game, gd, false, Defense, ability_mgr)
    confirm(not fog_flags.recon_air_ready and not fog_flags.bomber_ready and not fog_flags.balloon_ready)
    states.TacticalHeavyFogLockout = nil

    -- Balloon recon uses AdjustBalloons without dispatching a suicide infantry scout.
    local inf_moves = 0
    local recon_ctx = {
        game = game,
        data = gd,
        ability_mgr = ability_mgr,
        server = {
            Order_Company_With_Target_Position = function()
                inf_moves = inf_moves + 1
                return true
            end,
        },
    }
    confirm(AttackAdapter.execute_recon(recon_ctx, { x = 100, y = 3600 }, 'balloon', { id = 99 }))
    confirm(ability_mgr.adjusted == 1 and inf_moves == 0)

    wings = 0
    gd.PlayerFaction = 'Faction1'
    confirm(
        AttackAdapter.resolve_air_mission(game, gd, 'BOMBING_RUN') == 'COMPANY_AIRCRAFT_BRITISH_BOMBING_RUN'
    )
end

local function collect_persona_mix(pid, eras, supplies, targets, full_assets)
    local counts = {}
    for ei = 1, #eras do
        for si = 1, #supplies do
            for ti = 1, #targets do
                local spec, sc, best = AttackRule.select_fire_support(
                    AttackData,
                    targets[ti],
                    eras[ei],
                    supplies[si],
                    full_assets,
                    pid
                )
                confirm(spec ~= nil and best > 0)
                confirm(sc >= best * (1.0 - AttackData.persona_margin) - 1e-9)
                if eras[ei].id == 'early' then
                    confirm(spec.id ~= 'bomber_offense' and spec.id ~= 'smoke' and spec.id ~= 'rolling')
                end
                counts[spec.id] = (counts[spec.id] or 0) + 1
            end
        end
    end
    return counts
end

local function test_persona_fire_support_margin_and_mix()
    -- (a) Exhaustive invariant: NO persona ever picks an option worse than 15% below best affordable era-legal score.
    local personas = { 'SIEGE_BREAKER', 'IRON_BASTION', 'OPERATIONAL_OPPORTUNIST', 'ELASTIC_COUNTERPUNCHER' }
    local eras = { AttackData.eras.early, AttackData.eras.mid, AttackData.eras.late }
    local supplies = { 120, 260, 520, 650 }
    local targets = {
        { id = 1, kind = 'SPUR_MG', x = 0, y = 8000 },
        { id = 2, kind = 'SPUR_MG_CONCRETE', x = 0, y = 8000 },
        { id = 3, kind = 'FIRING_TRENCH', x = 0, y = 8000 },
    }
    local full_assets = {
        light_ready = true,
        heavy_ready = true,
        rolling_ready = true,
        smoke_ready = true,
        airburst_ready = true,
        gas_ready = true,
        siege_ready = true,
        bomber_ready = true,
        wave_advancing = true,
    }
    local mixes = {}
    for pi = 1, #personas do
        mixes[personas[pi]] = collect_persona_mix(personas[pi], eras, supplies, targets, full_assets)
    end
    -- (b) Distinct fire-support mixes across personas:
    confirm((mixes.SIEGE_BREAKER.heavy_area or 0) > (mixes.OPERATIONAL_OPPORTUNIST.heavy_area or 0))
    confirm((mixes.OPERATIONAL_OPPORTUNIST.light_suppress or 0) > (mixes.SIEGE_BREAKER.light_suppress or 0))
    confirm((mixes.IRON_BASTION.smoke or 0) > 0)
    confirm((mixes.ELASTIC_COUNTERPUNCHER.rolling or 0) > 0)
end

local function has_receipt(list, target)
    for i = 1, #list do
        if list[i] == target then
            return true
        end
    end
    return false
end

local function make_stage2_live_env()
    local env = make_env()
    local receipts = {}
    local calls = { directors = 0, scouts = 0, coords = {}, fires = {}, moves = {}, air = {} }
    local hq = { id = 1, owner = 1, kind = 'TRENCH_HQ', x = 0, y = 0 }
    local c1 = { id = 11, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 1200, state = 'STATE_IDLE' }
    local c2 = { id = 12, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 100, y = 1200, state = 'STATE_IDLE' }
    local c3 = { id = 13, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 200, y = 1200, state = 'STATE_IDLE' }
    local c4 = { id = 14, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 300, y = 1200, state = 'STATE_IDLE' }
    local bat = { id = 21, owner = 1, kind = 'TRENCH_ARTILLERY_LIGHT_00', x = 0, y = 200 }
    local spur = { id = 901, owner = 2, kind = 'TRENCH_SPUR_MG_00', x = 100, y = 3600 }
    local trench = { id = 902, owner = 2, kind = 'FIRING_TRENCH_BASIC', x = 100, y = 4200 }
    local enemy_objs = { spur, trench }
    local off_cos = { c1, c2, c3, c4 }
    local def_raw_list = { { id = 51, gameReference = c1, behaviors = { State = 'STATE_SPAWN' } } }
    local def_list = {
        GetList = function()
            return def_raw_list
        end,
    }
    local gd = {
        AIPlayer = 1,
        HumanPlayer = 2,
        PlayerFaction = 'Faction2',
        OffensiveMode = true,
        IsNotHistorical = true,
        TutorialActive = false,
        DefenseAmbushDelay = 45,
        CeaseFire = true,
        Surrender = false,
        GamePhase = 'GAME_PHASE_TACTICAL_BATTLE',
        MyHQTrench = hq,
        AllMyArtillery = { bat },
        Currency_CampaignMinimumSupplement = 100,
        Currency_SpurPurchaseMinimumSupplement = 100,
        Currency_TrenchPurchaseMinimumSupplement = 50,
        Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50,
        ObjectsToTrack = { COMPANY_INF_GERMAN_00 = 'INFANTRY', FIRING_TRENCH_BASIC = 'TRENCH' },
        Assets = {
            DefensiveTrenches = {},
            DefensiveCompanies = def_list,
            OffensiveCompanies = off_cos,
        },
    }
    env.AIData = gd
    env.InitializeAI = function() end
    env.LoadGameplayData = function() end
    env.PreBattleManager = {
        PurchaseTrenches = function()
            return 0
        end,
        Supplement = function()
            return 50
        end,
    }
    env.OffenseManager = {
        Init = function(_, _, _)
            return true
        end,
        Director = function()
            calls.directors = calls.directors + 1
            return 'stock_director'
        end,
        ScoutCheck = function()
            calls.scouts = calls.scouts + 1
            return 'stock_scout'
        end,
        CoordinateAttackers = function(_, data)
            calls.coords[#calls.coords + 1] = {
                count = type(data) == 'table' and type(data.Companies) == 'table' and #data.Companies or -1,
                fire = type(data) == 'table' and data.FireArtillery == true,
                targets = type(data) == 'table' and data.Targets or nil,
            }
            return 'stock_coord'
        end,
    }
    env.DefenseManager = {
        GamePhaseStarted = true,
        AllocateDefenses = function() end,
        AllocateTrenches = function(_, list, _, _)
            calls.alloc_trenches = calls.alloc_trenches or {}
            calls.alloc_trenches[#calls.alloc_trenches + 1] = list
        end,
    }
    env.AbilityManager = {
        LaunchAirMission = function(_, pos, mission)
            calls.air[#calls.air + 1] = { x = pos.x, y = pos.y, mission = mission }
            return { id = 777 }, {}
        end,
        RequestArtillery = function(_, _)
            calls.req_arty = (calls.req_arty or 0) + 1
            return true
        end,
    }
    env.Misc = {
        GetObjectsInRadius = function() end,
        IsObjectValid = function()
            return true
        end,
    }
    local function field_of(key)
        return function(obj)
            return obj and obj[key]
        end
    end
    env.PGGame = {
        Get_Is_Campaign = function()
            return false
        end,
        Is_Object_Valid = function(obj)
            return obj ~= nil
        end,
        Get_Object_ID = field_of('id'),
        Get_Object_Owner_Player = field_of('owner'),
        Get_Object_Type_Name = field_of('kind'),
        Get_Object_X = field_of('x'),
        Get_Object_Y = field_of('y'),
        Get_Company_Health = field_of('hp'),
        Get_Player_Currency = function()
            return 220
        end,
        Register_Object_Signal = function(obj, sig, fn)
            calls.signals = calls.signals or {}
            local h = { obj = obj, sig = sig, fn = fn, active = true }
            calls.signals[#calls.signals + 1] = h
            return h
        end,
        Unregister_Object_Signal = function(h)
            if type(h) == 'table' then
                h.active = false
            end
        end,
        Is_Object_In_State = function(o, st)
            return type(o) == 'table' and o[st] == true
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Collect_Player_Objects = function(set, player)
            if player == 2 then
                for i = 1, #enemy_objs do
                    set[#set + 1] = enemy_objs[i]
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
        Create_Timer = function()
            return 't1'
        end,
        Start_Timer = function() end,
        Is_Timer_Active = function()
            return false
        end,
        Stop_Timer = function() end,
    }
    env.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return 0
        end,
        Can_See_Position = function()
            return true
        end,
        Can_Ability_Target_Position = function()
            return true
        end,
        Use_Ability_Item_With_Target_Position = function(_, ab, x, y, facing)
            calls.fires[#calls.fires + 1] = { ab = ab, x = x, y = y, facing = facing }
            return true
        end,
        Order_Company_Ungarrison = function(c)
            calls.ungarrisons = calls.ungarrisons or {}
            calls.ungarrisons[#calls.ungarrisons + 1] = c.id
            return true
        end,
        Order_Company_With_Target_Position = function(c, act, x, y)
            calls.moves[#calls.moves + 1] = { id = c.id, act = act, x = x, y = y }
            return true
        end,
    }
    local Fortify = load_pure('AI/V2_Strategies/V2_AI_Fortify.lua')
    local mods = {
        ['AI.TGWAI'] = true,
        ['V2.Core'] = Core,
        ['V2.Store'] = Store,
        ['V2.Util'] = Util,
        ['V2.Mechanics.enemy_commanderData'] = CommanderData,
        ['V2.Mechanics.enemy_commander'] = Commander,
        ['V2.Mechanics.enemy_commander_attackData'] = AttackData,
        ['V2.Mechanics.enemy_commander_attack'] = AttackRule,
        ['AI.V2_Strategies.V2_AI_Fortify'] = Fortify,
        ['AI.V2_Strategies.V2_AI_Defense'] = Defense,
        ['AI.V2_Strategies.V2_AI_Attack'] = AttackAdapter,
        ['AI.V2_TESTAiStage2'] = load_mod(
            (arg[1] and (arg[1] .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage2.lua',
            make_env()
        ),
    }
    env.require = function(name)
        if mods[name] ~= nil then
            return mods[name]
        end
        if string.sub(name, 1, 12) == 'AI.V2_TEST2_' then
            receipts[#receipts + 1] = name
            return true
        end
        error('unexpected require: ' .. tostring(name))
    end
    load_mod(root_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    if not arg[1] then
        env.V2_BestAI_AttachWitness(mods['AI.V2_TESTAiStage2'].create(env.require))
    end
    return env, gd, calls, receipts, { off_cos = off_cos, enemy_objs = enemy_objs }
end

local function test_stage2_coordinate_attackers_wrapper()
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    env.OffenseManager:Init(1, gd)
    confirm(gd.DefenseAmbushDelay == 0 and gd.CeaseFire == false)
    confirm(
        has_receipt(receipts, 'AI.V2_TEST2_atk_delegate_ok')
            and has_receipt(receipts, 'AI.V2_TEST2_atk_mode_on')
    )
    env.OffenseManager:Director()
    env.OffenseManager:ScoutCheck()
    confirm(
        calls.directors == 0 and calls.scouts == 0 and has_receipt(receipts, 'AI.V2_TEST2_scout_suppressed')
    )
    -- Pure unallocated STATE_SPAWN offensive list is suppressed; DefensiveCompanies passes through intact!
    local targets = { refs.enemy_objs[1] }
    env.OffenseManager:CoordinateAttackers({
        Companies = { { id = 81, behaviors = { State = 'STATE_SPAWN' } } },
        Targets = targets,
        FireArtillery = true,
    })
    confirm(#calls.coords == 0)
    -- DefensiveCompanies passes through intact for defensive micro, but with FireArtillery forced false
    -- while Stage 2 owns attack fire support (and stock AbilityManager:RequestArtillery is suppressed!).
    env.OffenseManager:CoordinateAttackers({
        Companies = gd.Assets.DefensiveCompanies:GetList(),
        Targets = targets,
        FireArtillery = true,
    })
    confirm(#calls.coords == 1 and calls.coords[1].count == 1 and calls.coords[1].fire == false)
    env.AbilityManager:RequestArtillery({ Target = targets[1] })
    confirm((calls.req_arty or 0) == 0)
    env.OffenseManager:CoordinateAttackers({
        Companies = {
            { id = 82, behaviors = { State = 'STATE_SPAWN' } },
            { id = 83, behaviors = { State = 'STATE_IDLE' } },
            { id = 84, behaviors = { State = 'STATE_IDLE' } },
        },
        Targets = targets,
        FireArtillery = true,
    })
    confirm(#calls.coords == 2 and calls.coords[2].count == 2 and calls.coords[2].targets == targets)
end

local function test_stage2_live_wrappers_fallback_and_witness()
    local env, gd, _, receipts, refs = make_stage2_live_env()
    env.OffenseManager:Init(1, gd)
    -- Confirm FIRING_TRENCH_BASIC is collected alongside the MG spur in live snapshots.
    local live_snap = AttackAdapter.collect_enemy_snapshot({
        game = env.PGGame,
        server = env.PGServer,
        defense = Defense,
        attack_rule = AttackRule,
        data = gd,
    })
    confirm(#live_snap == 2 and live_snap[2].type_name == 'FIRING_TRENCH_BASIC')

    -- Live attack ticks: recon -> prep fire -> wave launch -> move into range -> wave arrived + tick receipts.
    for _ = 1, 5 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(
        has_receipt(receipts, 'AI.V2_TEST2_atk_axis_picked')
            and has_receipt(receipts, 'AI.V2_TEST2_atk_recon_sent')
    )
    confirm(
        has_receipt(receipts, 'AI.V2_TEST2_atk_prep_fired')
            and has_receipt(receipts, 'AI.V2_TEST2_atk_fire_light')
    )
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_wave_launched'))
    for i = 1, #refs.off_cos do
        refs.off_cos[i].y = 3700
    end
    for _ = 6, 10 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_wave_arrived'))
    confirm(has_receipt(receipts, 'AI.V2_TEST2_ax_x_p00') and has_receipt(receipts, 'AI.V2_TEST2_ax_y_p04'))
    confirm(has_receipt(receipts, 'AI.V2_TEST2_vg_x_p00') and has_receipt(receipts, 'AI.V2_TEST2_vg_y_p04'))
    confirm(has_receipt(receipts, 'AI.V2_TEST2_in_see_y') and has_receipt(receipts, 'AI.V2_TEST2_atk_tick_20s'))
    confirm(has_receipt(receipts, 'AI.V2_TEST2_t020_e1') and has_receipt(receipts, 'AI.V2_TEST2_t020_c4'))
end

local function clone_plain_only(val)
    local t = type(val)
    if t == 'nil' or t == 'boolean' or t == 'number' or t == 'string' then
        return val
    end
    confirm(t == 'table', 'non-plain value in V2_BestAI_State: ' .. t)
    local out = {}
    for k, v in pairs(val) do
        out[clone_plain_only(k)] = clone_plain_only(v)
    end
    return out
end

local function test_stage2_mid_battle_save_reload()
    local env1 = make_stage2_live_env()
    env1.OffenseManager:Init(1, env1.AIData)
    for _ = 1, 5 do
        env1.V2_BestAI_DefenseTick()
    end
    local saved = clone_plain_only(env1.V2_BestAI_State)
    confirm(saved.mode == 'attack' and saved.attack_ticks == 5)
    local saved_atk = saved.root.slots.enemy_commander_attack.data
    local saved_axis = saved_atk.axis_id
    confirm(type(saved_axis) == 'number' and saved_atk.wave_launched == true)

    -- Simulate SaveLoad.lua reload into a brand-new VM: local HOST is fresh, only plain V2_BestAI_State restored.
    local env2, _, calls2, receipts2, refs2 = make_stage2_live_env()
    env2.V2_BestAI_State = saved
    env2.OffenseManager:Director()
    confirm(calls2.directors == 0)
    for i = 1, #refs2.off_cos do
        refs2.off_cos[i].y = 3700
    end
    env2.V2_BestAI_DefenseTick()
    confirm(env2.V2_BestAI_State.attack_ticks == 6)
    local post = env2.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(post.axis_id == saved_axis and post.wave_arrived == true)
    confirm(has_receipt(receipts2, 'AI.V2_TEST2_atk_wave_arrived'))
    confirm(not has_receipt(receipts2, 'AI.V2_TEST2_atk_fallback'))
end

local function test_stage2_prep_fire_refusal_and_hq_scramble_isolation()
    -- (a) Refused fire support (Can_Ability_Target_Position == false) must NEVER deadlock PREP_FIRE;
    -- wave must still launch and advance cleanly.
    local env, gd, calls, receipts = make_stage2_live_env()
    env.PGServer.Can_Ability_Target_Position = function()
        return false
    end
    env.OffenseManager:Init(1, gd)
    for _ = 1, 8 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(#calls.fires == 0)
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_wave_launched'))

    -- (b) Pure reducer caps PREP_FIRE attempts at cfg.max_prep_ticks even if targets never mark suppressed.
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local objs =
        { { id = 901, type_name = 'TRENCH_SPUR_MG_00', x = 0, y = 4000, visible = true, scouted = true } }
    local launched = false
    for _ = 1, AttackData.max_prep_ticks + 2 do
        local st = dispatch_attack_tick(rt, root, 'early', 500, objs, { light_ready = true })
        if st.last_order == 'ADVANCE_WAVE' then
            launched = true
            break
        end
    end
    confirm(launched)

    -- (c) Same-tick SCRAMBLE_HQ + ADVANCE_WAVE pops the scrambled company from forces.infantry so
    -- execute_wave never overwrites its HQ garrison order with 'Attack'.
    local env_s, gd_s, calls_s, _, refs_s = make_stage2_live_env()
    local garrisons = {}
    env_s.PGServer.Order_Company_Garrison_Trench = function(c, tr)
        garrisons[#garrisons + 1] = { id = c.id, tr = tr }
        return true
    end
    env_s.PGGame.Get_Companies_Occupying_Trench = function() end
    -- Place an enemy inside HQ threat radius (<= 3600u of HQ at 0,0) and skip recon/prep directly to wave launch.
    refs_s.enemy_objs[#refs_s.enemy_objs + 1] = {
        id = 903,
        owner = 2,
        kind = 'COMPANY_INF_BRITISH_00',
        x = 0,
        y = 1800,
    }
    env_s.OffenseManager:Init(1, gd_s)
    local last_id = refs_s.off_cos[#refs_s.off_cos].id
    for _ = 1, 6 do
        calls_s.moves = {}
        garrisons = {}
        env_s.V2_BestAI_DefenseTick()
        if #garrisons > 0 and #calls_s.moves > 0 then
            local scrambled_id = garrisons[1].id
            confirm(scrambled_id == last_id)
            for i = 1, #calls_s.moves do
                confirm(calls_s.moves[i].id ~= scrambled_id)
            end
            break
        end
    end
    confirm(#garrisons > 0)
end

local function test_stage2_guards_and_stock_fallback()
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    env.OffenseManager:Init(1, gd)
    -- Historical Battle and Tutorial keep Director/ScoutCheck/CoordinateAttackers on stock.
    gd.IsNotHistorical = false
    env.OffenseManager:Director()
    env.OffenseManager:ScoutCheck()
    confirm(calls.directors == 1 and calls.scouts == 1)
    gd.IsNotHistorical = true
    gd.TutorialActive = true
    env.OffenseManager:Director()
    confirm(calls.directors == 2)
    gd.TutorialActive = false

    -- Automatic stock fallback on missing/empty snapshot: emits atk_fallback and returns Director/ScoutCheck to stock!
    refs.enemy_objs[1], refs.enemy_objs[2] = nil, nil
    gd.Assets.DefensiveCompanies = nil
    for i = 1, #refs.off_cos do
        refs.off_cos[i] = nil
    end
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_fallback'))
    env.OffenseManager:Director()
    env.OffenseManager:ScoutCheck()
    confirm(calls.directors == 3 and calls.scouts == 2)
    -- Stage 2 diagnostic HP probe & ObjectHealthChanged signal receipts (`hp_raw`, `hp_drop`, `dmg_sig`).
    local env_hp, gd_hp, calls_hp, rec_hp, refs_hp = make_stage2_live_env()
    refs_hp.off_cos[1].hp = 100
    env_hp.OffenseManager:Init(1, gd_hp)
    env_hp.V2_BestAI_DefenseTick()
    confirm(has_receipt(rec_hp, 'AI.V2_TEST2_hp_raw') and not has_receipt(rec_hp, 'AI.V2_TEST2_dmg_sig'))
    confirm(calls_hp.signals and #calls_hp.signals >= 1)
    refs_hp.off_cos[1].hp = 70
    calls_hp.signals[1].fn({ Object = refs_hp.off_cos[1], OldHealth = 600, NewHealth = 420 }, nil)
    env_hp.V2_BestAI_DefenseTick()
    confirm(has_receipt(rec_hp, 'AI.V2_TEST2_hp_drop') and has_receipt(rec_hp, 'AI.V2_TEST2_dmg_sig'))

    -- Disabled enemy_commander_attack slot (e.g. after Core validation failure) must fall back to stock Director!
    local env_dis, gd_dis, calls_dis = make_stage2_live_env()
    env_dis.OffenseManager:Init(1, gd_dis)
    env_dis.V2_BestAI_StoreRoot().slots.enemy_commander_attack.disabled = true
    env_dis.OffenseManager:Director()
    env_dis.AbilityManager:RequestArtillery({})
    confirm(calls_dis.directors == 1 and calls_dis.req_arty == 1)
end

local function make_p221a_french_woods_env()
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    -- 14 rear German defenders sitting at y=1000 + 6 front assault companies starting at y=2200 -> 8000u axis!
    local def_entries = {}
    local cleared = {}
    for i = 1, 14 do
        local rear_co =
            { id = 500 + i, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = -2000 + i * 250, y = 1000 }
        def_entries[#def_entries + 1] = {
            id = rear_co.id,
            gameReference = rear_co,
            behaviors = { State = 'STATE_IDLE', Behaviors = { 'ControlArea' } },
        }
    end
    refs.off_cos = {}
    for i = 1, 6 do
        local atk_co = { id = 600 + i, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = -300 + i * 100, y = 2200 }
        refs.off_cos[i] = atk_co
        def_entries[#def_entries + 1] = {
            id = atk_co.id,
            gameReference = atk_co,
            behaviors = { State = 'STATE_IDLE', Behaviors = { 'ControlArea' } },
        }
    end
    gd.Assets.DefensiveCompanies = {
        GetList = function()
            return def_entries
        end,
        GetObjects = function()
            local objs = {}
            for i = 1, #def_entries do
                objs[i] = def_entries[i].gameReference
            end
            return objs
        end,
        FindObject = function(_, ref)
            for i = 1, #def_entries do
                if def_entries[i].gameReference == ref then
                    return def_entries[i]
                end
            end
            return nil
        end,
        ClearBehaviors = function(entry)
            cleared[entry.id] = true
            entry.behaviors.Behaviors = {}
        end,
    }
    gd.Assets.OffensiveCompanies = {
        GetObjects = function()
            return {}
        end,
    }
    refs.enemy_objs[1] = { id = 901, owner = 2, kind = 'TRENCH_SPUR_MG_00', x = 0, y = 10000 }
    refs.enemy_objs[2] = { id = 902, owner = 2, kind = 'FIRING_TRENCH_BASIC_00', x = 0, y = 10000 }
    env.PGGame.Get_Trench_Occupied_By_Company = function(c)
        return c.y <= 2200 and { id = 99 } or nil
    end
    return env, gd, calls, receipts, refs, def_entries, cleared
end

local function advance_p221a_wave(refs)
    for i = 1, #refs.off_cos do
        refs.off_cos[i].y = math.min(10000, refs.off_cos[i].y + 350)
    end
end

local function test_p221a_french_woods_vanguard_move_and_artillery_takeover()
    local env, gd, calls, receipts, refs, def_entries, cleared = make_p221a_french_woods_env()
    env.OffenseManager:Init(1, gd)
    local prep_tick, arrived_tick = nil, nil
    for tick = 1, 35 do
        env.V2_BestAI_DefenseTick()
        if not prep_tick and has_receipt(receipts, 'AI.V2_TEST2_atk_prep_fired') then
            prep_tick = tick
        end
        if not arrived_tick and has_receipt(receipts, 'AI.V2_TEST2_atk_wave_arrived') then
            arrived_tick = tick
            break
        end
        if has_receipt(receipts, 'AI.V2_TEST2_atk_wave_launched') then
            advance_p221a_wave(refs)
        end
    end
    -- Every ground move order uses stock 'MoveToLocation' (not 'Attack') + ungarrison + ClearBehaviors.
    confirm(#calls.moves >= 12 and calls.ungarrisons and #calls.ungarrisons >= 12)
    for i = 1, #calls.moves do
        confirm(calls.moves[i].act == 'MoveToLocation')
    end
    confirm(cleared[601] == true and cleared[606] == true)
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_wave_moving'))
    -- Stock AllocateTrenches must NOT pull active wave companies (12 of 20) back into rear trenches (20 - 12 = 8).
    env.DefenseManager:AllocateTrenches(def_entries, {}, false)
    confirm(calls.alloc_trenches and #calls.alloc_trenches == 1 and #calls.alloc_trenches[1] == 8)
    confirm(prep_tick ~= nil and arrived_tick ~= nil)
    confirm(arrived_tick >= prep_tick and (arrived_tick - prep_tick) * 2 <= 120)
    confirm(not has_receipt(receipts, 'AI.V2_TEST2_atk_fallback'))
end

local function test_stage2_review_edge_cases_assets_rolling_and_stall_release()
    -- (1) Assets.ARTILLERY_LIGHT / ARTILLERY_HEAVY fallback when AllMyArtillery is empty, plus rolling facing 0 vs 180.
    local env, gd, calls = make_stage2_live_env()
    local light_bat = { id = 711, owner = 1, kind = 'COMPANY_ARTY_GERMAN_FIELD_GUN_00' }
    local heavy_bat = { id = 712, owner = 1, kind = 'COMPANY_ARTY_GERMAN_HOWITZER_00' }
    gd.AllMyArtillery = {}
    gd.Assets.ARTILLERY_LIGHT = {
        GetObjects = function()
            return { light_bat }
        end,
    }
    gd.Assets.ARTILLERY_HEAVY = { heavy_bat }
    local flags, bats = AttackAdapter.collect_attack_assets(env.PGGame, gd, true, Defense, env.AbilityManager)
    confirm(flags.light_ready and flags.heavy_ready and bats.light == light_bat and bats.heavy == heavy_bat)
    local roll = AttackData.fire_support.rolling
    confirm(
        AttackAdapter.execute_fire_support(
            { game = env.PGGame, server = env.PGServer, data = gd, defense = Defense, hq_y = 0 },
            bats.light,
            roll,
            { x = 0, y = 4000 }
        )
    )
    confirm(#calls.fires == 1 and calls.fires[1].facing == 0)
    confirm(
        AttackAdapter.execute_fire_support(
            { game = env.PGGame, server = env.PGServer, data = gd, defense = Defense, hq_y = 8000 },
            bats.light,
            roll,
            { x = 0, y = 4000 }
        )
    )
    confirm(#calls.fires == 2 and calls.fires[2].facing == 180)

    -- (2) Axis stall reset at wave_stall_ticks (60) releases active_wave_ids back to stock AllocateTrenches,
    -- and a stationary wave must NOT emit atk_wave_moving.
    local env_st, gd_st, calls_st, rec_st, refs_st = make_stage2_live_env()
    env_st.OffenseManager:Init(1, gd_st)
    local def_list = {
        { id = refs_st.off_cos[1].id, gameReference = refs_st.off_cos[1] },
        { id = 999, gameReference = { id = 999 } },
    }
    for _ = 1, 6 do
        env_st.V2_BestAI_DefenseTick()
    end
    confirm(next(env_st.V2_BestAI_State.active_wave_ids) ~= nil)
    confirm(not has_receipt(rec_st, 'AI.V2_TEST2_atk_wave_moving'))
    -- Drive stationary wave until resolve_axis stalls at wave_stall_ticks (60) and releases active_wave_ids.
    local released = false
    for _ = 1, AttackData.wave_stall_ticks + 4 do
        env_st.V2_BestAI_DefenseTick()
        if next(env_st.V2_BestAI_State.active_wave_ids) == nil then
            env_st.DefenseManager:AllocateTrenches(def_list, {}, false)
            if calls_st.alloc_trenches and #calls_st.alloc_trenches[#calls_st.alloc_trenches] == 2 then
                released = true
                break
            end
        end
    end
    confirm(released and not has_receipt(rec_st, 'AI.V2_TEST2_atk_wave_moving'))

    -- (3) failed_fire_ids 3-tick TTL: after Can_Ability_Target_Position flips false -> true, prep fire retries!
    local env_rt, gd_rt, calls_rt, rec_rt, refs_rt = make_stage2_live_env()
    local allow_fire = false
    env_rt.PGServer.Can_Ability_Target_Position = function()
        return allow_fire
    end
    refs_rt.enemy_objs[2] = nil
    env_rt.OffenseManager:Init(1, gd_rt)
    -- Tick 1: recon, Tick 2: prep fire refused -> recorded in failed_fire_ids with 3-tick TTL.
    env_rt.V2_BestAI_DefenseTick()
    env_rt.V2_BestAI_DefenseTick()
    confirm(#calls_rt.fires == 0 and not has_receipt(rec_rt, 'AI.V2_TEST2_atk_prep_fired'))
    allow_fire = true
    for _ = 1, 5 do
        env_rt.V2_BestAI_DefenseTick()
    end
    confirm(#calls_rt.fires >= 1 and has_receipt(rec_rt, 'AI.V2_TEST2_atk_prep_fired'))
end

local function test_p221b_classify_and_origin_guard()
    -- P221b regression: non-combat inventory/ability/pawn objects with 'HQ' MUST be rejected,
    -- while Control Points and real HQ trenches classify cleanly.
    confirm(AttackRule.classify_object('UNIVERSAL_HQ_Siege_Barrage_Ability_Inventory') == nil)
    confirm(AttackRule.classify_object('Strategic_Map_Pawn_HQ_BRITISH') == nil)
    local k_cp, rev_cp = AttackRule.classify_object('CAPTURE_POINT_ALLIED_02_000')
    local k_hq, rev_hq = AttackRule.classify_object('TRENCH_HQ_TRIANGLE_00')
    confirm(k_cp == 'CONTROL_POINT' and rev_cp == true)
    confirm(k_hq == 'HQ' and rev_hq == true)
    -- Get_Nearest_Passable_Point returning (false, 0, 0) must fall back to clamped (x, y), never (0, 0).
    local got_x, got_y = nil, nil
    local ok_fb = Defense.issue_ground_move({
        data = { AIPlayer = 1 },
        game = {
            Get_Map_Playable_Boundary_Coordinates = function()
                return { MinX = -5000, MaxX = 5000, MinY = -5000, MaxY = 5000 }
            end,
            Get_Nearest_Passable_Point = function()
                return false, 0, 0
            end,
        },
        server = {
            Order_Company_With_Target_Position = function(_, act, x, y)
                confirm(act == 'MoveToLocation')
                got_x, got_y = x, y
                return true
            end,
        },
    }, { id = 77 }, 6200, -3100)
    confirm(ok_fb and got_x == 5000 and got_y == -3100)
end

local function test_p221b_phantom_hq_rejection_control_points_and_post_arrival_press()
    test_p221b_classify_and_origin_guard()
    -- AttackTargets.Targets Control Points + LOS-spotted defenders pull axis to defended CP C,
    -- while (0, 0) non-visible revealed works & inventory objects are filtered out, bounds clamp,
    -- Get_Nearest_Passable_Point snaps moves, and WAVE_ARRIVED ungarrisons before object Attack.
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    local inv0 = { id = 990, owner = 2, kind = 'UNIVERSAL_HQ_Siege_Barrage_Ability_Inventory', x = 0, y = 0 }
    local origin_work = { id = 989, owner = 2, kind = 'TRENCH_HQ_TRIANGLE_00', x = 0, y = 0 }
    local cp_a = { id = 991, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = -6000, y = -3000 }
    local cp_c = { id = 992, owner = 2, kind = 'CAPTURE_POINT_ALLIED_03_000', x = 6000, y = -3000 }
    local br_inf1 = { id = 993, owner = 2, kind = 'COMPANY_INFANTRY_BRITISH_00', x = 5800, y = -2900 }
    local br_inf2 = { id = 994, owner = 2, kind = 'COMPANY_INFANTRY_BRITISH_00', x = 6200, y = -2900 }
    refs.enemy_objs[1] = inv0
    refs.enemy_objs[2] = origin_work
    gd.MyHQTrench = { id = 1, owner = 1, kind = 'TRENCH_HQ', x = -8000, y = 10000 }
    gd.AttackTargets = { Targets = { cp_a, cp_c }, HQTrench = nil }
    gd.SpottedEnemyCompanies = { [br_inf1] = true, [br_inf2] = true }
    env.PGServer.Can_See_Position = function(_, x, y)
        return x > 4000 and y < 0
    end
    local passable_called = 0
    local attack_obj_calls = 0
    local ungarrison_before_obj_attack = 0
    local is_garrisoned = false
    env.PGGame.Get_Map_Playable_Boundary_Coordinates = function()
        return { MinX = -5500, MaxX = 5500, MinY = -5500, MaxY = 5500 }
    end
    env.PGGame.Get_Nearest_Passable_Point = function(_, cls, x, y)
        confirm(cls == 'GroundNormal' and x >= -5500 and x <= 5500 and y >= -5500 and y <= 5500)
        passable_called = passable_called + 1
        return true, x + 15, y - 15
    end
    env.PGGame.Get_Trench_Occupied_By_Company = function()
        return is_garrisoned and { id = 555 } or nil
    end
    env.PGServer.Order_Company_Ungarrison = function()
        if is_garrisoned then
            ungarrison_before_obj_attack = ungarrison_before_obj_attack + 1
            is_garrisoned = false
        end
        return true
    end
    env.PGServer.Order_Company_With_Target_Object = function(_, act, tgt)
        confirm(act == 'Attack' and (tgt == br_inf1 or tgt == br_inf2) and not is_garrisoned)
        attack_obj_calls = attack_obj_calls + 1
        return true
    end
    -- Origin guard rejects non-visible (0, 0) revealed works even when classify_object accepts the type name.
    local snap0 = AttackAdapter.collect_enemy_snapshot({
        game = env.PGGame,
        server = env.PGServer,
        defense = Defense,
        attack_rule = AttackRule,
        data = gd,
    })
    for i = 1, #snap0 do
        confirm(snap0[i].id ~= 989 and snap0[i].id ~= 990)
    end
    env.OffenseManager:Init(1, gd)
    for _ = 1, 5 do
        env.V2_BestAI_DefenseTick()
    end
    local st = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(st.axis_id == 992 and st.axis_x == 6000 and st.axis_y == -3000)
    confirm(has_receipt(receipts, 'AI.V2_TEST2_ax_x_p06') and has_receipt(receipts, 'AI.V2_TEST2_ax_y_m02'))
    confirm(passable_called >= 1 and #calls.moves >= 1)
    -- At 1500u from CP C, still CLOSING_WAVE (not premature WAVE_ARRIVED).
    for i = 1, #refs.off_cos do
        refs.off_cos[i].x = 6000
        refs.off_cos[i].y = -1500
    end
    env.V2_BestAI_DefenseTick()
    confirm(not has_receipt(receipts, 'AI.V2_TEST2_atk_wave_arrived'))
    -- Close to 400u of CP C & spotted British infantry while garrisoned -> ungarrisons BEFORE object Attack!
    is_garrisoned = true
    for i = 1, #refs.off_cos do
        refs.off_cos[i].x = 6000
        refs.off_cos[i].y = -2600
    end
    for _ = 1, 5 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_wave_arrived'))
    confirm(has_receipt(receipts, 'AI.V2_TEST2_vg_x_p06') and has_receipt(receipts, 'AI.V2_TEST2_vg_y_m02'))
    confirm(attack_obj_calls >= 1 and ungarrison_before_obj_attack >= 1)
end

local function test_stage3_calloff_hold_rebuild_and_ground_bought()
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local objs = {
        {
            id = 801,
            type_name = 'CAPTURE_POINT_ALLIED_01_000',
            x = 0,
            y = 8000,
            visible = true,
            scouted = true,
        },
    }
    local assets = { light_ready = false, heavy_ready = false }
    -- Tick 1: launch wave cleanly toward CP 801.
    local st1 = dispatch_attack_tick(rt, root, 'mid', 1000, objs, assets)
    confirm(st1.wave_launched == true and st1.last_order == 'ADVANCE_WAVE')

    local function dispatch_rebuild_step(wy, inf, losses, targets)
        rt.core.dispatch(rt, root, {
            kind = 'ai_attack_tick',
            round = 0,
            payload = {
                era = 'mid',
                hq_x = 0,
                hq_y = 0,
                wave_x = 0,
                wave_y = wy,
                supply = 500,
                ready_infantry = inf,
                ready_tanks = 1,
                attack_losses = losses,
                enemy_objects = targets,
                assets = assets,
            },
        })
        return root.slots.enemy_commander_attack.data
    end

    -- Tick 2: heavy losses (5.5 >= 5.0) with NO ground gained -> CALL_OFF_HOLD!
    local st2 = dispatch_rebuild_step(2000, 4, 5.5, objs)
    confirm(st2.phase == 'HOLD_REBUILD' and st2.last_order == 'CALL_OFF_HOLD' and st2.called_off == true)

    -- Save/Load validation preserves HOLD_REBUILD state cleanly through Store.start(..., saved, true).
    local reloaded = Store.start(rt, 0, clone_plain_only(root), true)
    confirm(
        reloaded.slots.enemy_commander_attack.data.phase == 'HOLD_REBUILD'
            and reloaded.slots.enemy_commander_attack.data.called_off == true
    )

    -- Stays in HOLD_REBUILD during rebuild_min_ticks, then resumes attacking once rebuilt!
    for _ = 1, AttackData.rebuild_min_ticks - 2 do
        confirm(dispatch_rebuild_step(500, 6, 0, objs).phase == 'HOLD_REBUILD')
    end
    local st_res = dispatch_rebuild_step(500, 6, 0, objs)
    confirm(st_res.phase ~= 'HOLD_REBUILD' and st_res.called_off == false and st_res.wave_launched == true)

    -- Losses that BUY ground (axis 801 captured -> replaced by 802) MUST NOT call off
    -- and MUST NOT spill capture-tick losses onto the newly planned axis on the next tick!
    local objs2 = {
        {
            id = 802,
            type_name = 'CAPTURE_POINT_ALLIED_02_000',
            x = 0,
            y = 10000,
            visible = true,
            scouted = true,
        },
    }
    local st_buy = dispatch_rebuild_step(7500, 6, 6.0, objs2)
    confirm(
        st_buy.phase ~= 'HOLD_REBUILD'
            and st_buy.axis_id == 802
            and st_buy.called_off == false
            and st_buy.axis_losses == 0
    )
    local st_after_buy = dispatch_rebuild_step(7500, 6, 0, objs2)
    confirm(st_after_buy.phase ~= 'HOLD_REBUILD' and st_after_buy.called_off == false)
end

local function test_stage3_collapse_rebuild_max_and_stall_pullback()
    -- (1) wave_collapsed_on_axis + rebuild_max_ticks exit on low supply.
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local objs = {
        {
            id = 811,
            type_name = 'CAPTURE_POINT_ALLIED_01_000',
            x = 0,
            y = 8000,
            visible = true,
            scouted = true,
        },
    }
    local assets = { light_ready = false, heavy_ready = false }
    local function step_low_sup(wy, inf, loss)
        rt.core.dispatch(rt, root, {
            kind = 'ai_attack_tick',
            round = 0,
            payload = {
                era = 'early',
                hq_x = 0,
                hq_y = 0,
                wave_x = 0,
                wave_y = wy,
                supply = 50,
                ready_infantry = inf,
                ready_tanks = 0,
                attack_losses = loss,
                enemy_objects = objs,
                assets = assets,
            },
        })
        return root.slots.enemy_commander_attack.data.phase
    end
    confirm(dispatch_attack_tick(rt, root, 'early', 1000, objs, assets).wave_launched == true)
    confirm(step_low_sup(3000, 2, 3.0) == 'HOLD_REBUILD')
    -- With low supply (50 < 150) and 3 infantry, exits HOLD_REBUILD at rebuild_max_ticks.
    for _ = 1, AttackData.rebuild_max_ticks - 2 do
        confirm(step_low_sup(500, 3, 0) == 'HOLD_REBUILD')
    end
    confirm(step_low_sup(500, 3, 0) ~= 'HOLD_REBUILD')

    -- (2) Stall-driven call-off pulls back active_wave_ids (preserved before stall reset) and
    -- 12-tick suppression TTL allows re-suppression after 24 s.
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    env.OffenseManager:Init(1, gd)
    for _ = 1, 6 do
        env.V2_BestAI_DefenseTick()
    end
    local fires_initial = #calls.fires
    confirm(fires_initial >= 1 and next(env.V2_BestAI_State.active_wave_ids) ~= nil)
    -- Advance past 12-tick suppression TTL -> battery re-suppresses the unsuppressed work!
    for _ = 1, 15 do
        env.V2_BestAI_DefenseTick()
    end
    confirm(#calls.fires > fires_initial)
    -- Simulate 2nd stall with active wave companies intact -> CALL_OFF_HOLD pulls them back to HQ (0, 0).
    local slot_data = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    slot_data.wave_launched = true
    slot_data.stalled_waves = AttackData.call_off_max_stalls - 1
    slot_data.phase_ticks = AttackData.wave_stall_ticks
    env.V2_BestAI_State.active_wave_ids = { [refs.off_cos[1].id] = true, [refs.off_cos[2].id] = true }
    local moves_before = #calls.moves
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_called_off'))
    confirm(#calls.moves >= moves_before + 2)
    confirm(calls.moves[#calls.moves].x == 0 and calls.moves[#calls.moves].y == 0)
end

local function test_stage3_role_target_matching_wounded_retreat_and_calloff_receipt()
    -- Role-matched targeting: German infantry pick British infantry (including ANTITANK infantry!)
    -- over closer British tank; German tank picks British tank; shattered infantry (80/400 = 20% < 25%)
    -- retreats toward HQ using Get_Company_Max_Health.
    local env, gd, calls, receipts, refs = make_stage2_live_env()
    local g_tank = { id = 15, owner = 1, kind = 'COMPANY_TANK_GERMAN_A7V_00', x = 100, y = 3700, hp = 360 }
    local g_shattered = { id = 16, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 100, y = 3750, hp = 80 }
    local br_tank = { id = 951, owner = 2, kind = 'UNIT_VEH_TANK_BRITISH_MKIV_00', x = 100, y = 3900 }
    local br_at_inf = { id = 952, owner = 2, kind = 'COMPANY_ANTITANK_INFANTRY_00', x = 100, y = 4300 }
    gd.ObjectsToTrack.COMPANY_TANK_GERMAN_A7V_00 = 'TANK'
    refs.off_cos[1].y = 3700
    refs.off_cos[1].hp = 360
    refs.off_cos[#refs.off_cos + 1] = g_tank
    refs.off_cos[#refs.off_cos + 1] = g_shattered
    gd.SpottedEnemyCompanies = { [br_tank] = true, [br_at_inf] = true }
    env.PGGame.Get_Company_Health = function(ref)
        return ref.hp or 360
    end
    env.PGGame.Get_Company_Max_Health = function()
        return 400
    end
    local atk_targets = {}
    env.PGServer.Order_Company_With_Target_Object = function(co, act, tgt)
        confirm(act == 'Attack')
        atk_targets[co.id] = tgt.id
        return true
    end
    local ctx = {
        game = env.PGGame,
        server = env.PGServer,
        defense = Defense,
        data = gd,
    }
    local vis_refs = AttackAdapter.collect_visible_enemy_refs(ctx)
    local sent, sent_ids = AttackAdapter.execute_wave(
        ctx,
        { g_tank, g_shattered, refs.off_cos[1], refs.off_cos[2], refs.off_cos[3] },
        { id = 902, x = 100, y = 4200 },
        3,
        6,
        vis_refs,
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent >= 3 and sent_ids[16] == nil)
    confirm(atk_targets[11] == 952 and atk_targets[15] == 951)
    confirm(#calls.moves >= 1 and calls.moves[1].x == 0 and calls.moves[1].y == 0)

    -- Live call-off driven by real polled Get_Company_Health drops (zero false loss when healthy).
    for i = 1, #refs.off_cos do
        refs.off_cos[i].y = 1200
        refs.off_cos[i].hp = 400
    end
    gd.Assets.OffensiveCompanies = {
        GetObjects = function()
            return refs.off_cos
        end,
    }
    env.OffenseManager:Init(1, gd)
    for _ = 1, 8 do
        env.V2_BestAI_DefenseTick()
        if env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data.wave_launched == true then
            break
        end
    end
    local st_ok = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(st_ok.wave_launched == true and (st_ok.axis_losses or 0) == 0)
    -- Drive real polled Get_Company_Health drops across 6 companies (400 -> 1 = ~5.98 company-equivalents >= 5.0)
    -- alongside ObjectHealthChanged contact signals so polled HP decides attack call-off cleanly.
    for i = 1, 6 do
        local c = refs.off_cos[i]
        c.hp = 1
        env.V2_BestAI_ObjectDamaged({ Object = c, OldHealth = 400, NewHealth = 1 }, { object = c })
    end
    env.V2_BestAI_DefenseTick()
    confirm(has_receipt(receipts, 'AI.V2_TEST2_atk_called_off'))
    confirm(next(env.V2_BestAI_State.active_wave_ids) == nil)

    -- P222a end-to-end regression: V2_BestAI_PurchaseTrenches -> on_fortify with working anchor/spawn doubles.
    local camp_recs = {}
    local w_mod = load_mod((arg[1] and (arg[1] .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage2.lua', env)
    local w_camp = w_mod.create(function(name)
        camp_recs[#camp_recs + 1] = name
        return true
    end)
    env.V2_BestAI_AttachWitness(w_camp)
    gd.OffensiveMode = true
    gd.ObjectsToTrack = gd.ObjectsToTrack or {}
    gd.ObjectsToTrack.COMMUNICATION_TRENCH_GERMAN = 'COMM'
    gd.ObjectsToTrack.FIRING_TRENCH_GERMAN = 'TRENCH'
    local anchor_obj = { id = 880, kind = 'FIRING_TRENCH_GERMAN', owner = 1 }
    env.Misc.IsObjectValid = function(o)
        return type(o) == 'table'
    end
    env.Misc.GetObjectsInRadius = function()
        return { anchor_obj }
    end
    local built_comms = { [1] = true, [2] = true }
    local spawned_ids = {}
    local layout = {
        { id = 1, ObjectType = 'COMMUNICATION_TRENCH_GERMAN', Position = { X = 0, Y = 0 } },
        { id = 2, ObjectType = 'COMMUNICATION_TRENCH_GERMAN', Position = { X = 100, Y = 0 } },
        { id = 3, ObjectType = 'COMMUNICATION_TRENCH_GERMAN', Position = { X = 200, Y = 0 } },
        { id = 4, ObjectType = 'COMMUNICATION_TRENCH_GERMAN', Position = { X = 300, Y = 0 } },
    }
    env.PreBattleManager.FindExistingObject = function(_, base)
        return built_comms[base.id] and base or nil
    end
    local allow_spawn = true
    env.PreBattleManager.SpawnAsset = function(_, _, base)
        if not allow_spawn then
            return nil
        end
        spawned_ids[#spawned_ids + 1] = base.id
        built_comms[base.id] = true
        return base, nil, 0
    end
    env.PreBattleManager.Purchase = function(_, _, sup)
        return math.max(0, sup - 50)
    end
    -- Case 1: exhausted pre-battle Supply (remaining == 0, built = 2 < 4) -> fortify_ok.
    local spent_tight = env.V2_BestAI_PurchaseTrenches(env.PreBattleManager, 1, 0, layout)
    confirm(spent_tight == 0)
    confirm(has_receipt(camp_recs, 'AI.V2_TEST2_fortify_ok'))
    confirm(not has_receipt(camp_recs, 'AI.V2_TEST2_fortify_fault'))
    -- Case 2: layout with only 2 anchored comm slots (< 4) and spare Supply -> spawns both slots, then fortify_ok.
    built_comms = {}
    spawned_ids = {}
    local few_recs = {}
    local w_few = w_mod.create(function(name)
        few_recs[#few_recs + 1] = name
        return true
    end)
    env.V2_BestAI_AttachWitness(w_few)
    local spent_few = env.V2_BestAI_PurchaseTrenches(env.PreBattleManager, 1, 200, { layout[1], layout[2] })
    confirm(spent_few == 100 and #spawned_ids == 2)
    confirm(has_receipt(few_recs, 'AI.V2_TEST2_fortify_ok'))
    confirm(not has_receipt(few_recs, 'AI.V2_TEST2_fortify_fault'))
    -- Case 3 (end-to-end negative): 4 open anchored comm slots, ample Supply, OffensiveMode == true,
    -- SpawnAsset returns nil -> exhausted == false -> MUST emit AI.V2_TEST2_fortify_fault.
    built_comms = {}
    allow_spawn = false
    local fail_recs = {}
    local w_fail = w_mod.create(function(name)
        fail_recs[#fail_recs + 1] = name
        return true
    end)
    env.V2_BestAI_AttachWitness(w_fail)
    local spent_fail = env.V2_BestAI_PurchaseTrenches(env.PreBattleManager, 1, 200, layout)
    confirm(spent_fail == 0)
    confirm(has_receipt(fail_recs, 'AI.V2_TEST2_fortify_fault'))
    confirm(not has_receipt(fail_recs, 'AI.V2_TEST2_fortify_ok'))
    -- Case 4: non-zero free-Supply supplements MUST emit fortify_fault even when built >= target.
    local dirty_recs = {}
    local w_dirty = w_mod.create(function(name)
        dirty_recs[#dirty_recs + 1] = name
        return true
    end)
    local dirty_gd = {
        OffensiveMode = true,
        Currency_CampaignMinimumSupplement = 100,
        Currency_SpurPurchaseMinimumSupplement = 0,
        Currency_TrenchPurchaseMinimumSupplement = 0,
        Currency_CommunicationsTrenchPurchaseMinimumSupplement = 0,
    }
    w_dirty.on_fortify({ id = 'ELASTIC_COUNTERPUNCHER' }, dirty_gd, 4, 4, true)
    confirm(has_receipt(dirty_recs, 'AI.V2_TEST2_fortify_fault'))
end

local function test_stage3b_pruned_136_wave_mass_smoke_and_cp_priority()
    -- (1) #6 Control Point +3500 axis priority beats a closer peripheral firing trench so breakthroughs chain CPs.
    local works = {
        { id = 1, kind = 'FIRING_TRENCH', x = 0, y = 2000, visible = true },
        { id = 2, kind = 'CONTROL_POINT', x = 0, y = 7000, visible = true },
    }
    local axis = AttackRule.plan_axis(AttackData, works, 0, 0, {})
    confirm(axis ~= nil and axis.id == 2 and axis.kind == 'CONTROL_POINT')

    -- (2) #3 Late-War approach smoke screen wins when wave_advancing & not smoke_active, aims 500..1100u
    -- ahead of enemy line toward vanguard, and yields to rolling while smoke_active == true (no double-smoking).
    local late = AttackData.eras.late
    local trench = { id = 30, kind = 'FIRING_TRENCH', x = 0, y = 4000, visible = true }
    local assets_fresh = {
        light_ready = true,
        heavy_ready = true,
        rolling_ready = true,
        smoke_ready = true,
        wave_advancing = true,
        smoke_active = false,
    }
    local sp_smoke =
        AttackRule.select_fire_support(AttackData, trench, late, 300, assets_fresh, 'ELASTIC_COUNTERPUNCHER')
    confirm(sp_smoke ~= nil and sp_smoke.id == 'smoke')
    local assets_active = {
        light_ready = true,
        heavy_ready = true,
        rolling_ready = true,
        smoke_ready = true,
        wave_advancing = true,
        smoke_active = true,
    }
    local sp_next =
        AttackRule.select_fire_support(AttackData, trench, late, 300, assets_active, 'ELASTIC_COUNTERPUNCHER')
    confirm(sp_next ~= nil and sp_next.id == 'rolling')
    -- IRON_BASTION (rank-1 smoke pref) and concrete targets must still exclude smoke while smoke_active == true.
    local sp_bastion =
        AttackRule.select_fire_support(AttackData, trench, late, 300, assets_active, 'IRON_BASTION')
    confirm(sp_bastion ~= nil and sp_bastion.id ~= 'smoke')
    local concrete = { id = 31, kind = 'SPUR_MG_CONCRETE', x = 0, y = 4000, visible = true }
    local sp_conc =
        AttackRule.select_fire_support(AttackData, concrete, late, 300, assets_active, 'IRON_BASTION')
    confirm(sp_conc ~= nil and sp_conc.id ~= 'smoke')

    -- Verify smoke_aim_point offsets 500..1100u ahead of target toward vanguard (wave_y=2000 -> aim_y=3100),
    -- bisects medium range (d=400 -> offset=200, strictly between target and wave), and keeps target at d<300.
    local env, gd, calls = make_stage2_live_env()
    local light_bat = { id = 731, owner = 1, kind = 'COMPANY_ARTY_GERMAN_FIELD_GUN_00' }
    local ok_smk = AttackAdapter.execute_fire_support({
        game = env.PGGame,
        server = env.PGServer,
        data = gd,
        defense = Defense,
        wave_x = 0,
        wave_y = 2000,
    }, light_bat, AttackData.fire_support.smoke, trench)
    confirm(ok_smk == true and #calls.fires == 1)
    confirm(calls.fires[1].y >= 2900 and calls.fires[1].y <= 3500)
    local ok_mid = AttackAdapter.execute_fire_support({
        game = env.PGGame,
        server = env.PGServer,
        data = gd,
        defense = Defense,
        wave_x = 0,
        wave_y = 3600,
    }, light_bat, AttackData.fire_support.smoke, trench)
    confirm(ok_mid == true and #calls.fires == 2 and math.abs(calls.fires[2].y - 3800) < 1e-6)
    local ok_close = AttackAdapter.execute_fire_support({
        game = env.PGGame,
        server = env.PGServer,
        data = gd,
        defense = Defense,
        wave_x = 0,
        wave_y = 3800,
    }, light_bat, AttackData.fire_support.smoke, trench)
    confirm(ok_close == true and #calls.fires == 3 and math.abs(calls.fires[3].y - 4000) < 1e-6)
end

local function make_late_smoke_env(forced_persona, enemies, with_heavy, inf_count)
    local lenv, lgd, lcalls, lreceipts, lrefs = make_stage2_live_env()
    if forced_persona ~= nil then
        lenv.V2_BestAI_AttachWitness({ forced_persona = forced_persona })
    end
    local orig_in_state = lenv.PGGame.Is_Object_In_State
    lenv.PGGame.Is_Object_In_State = function(o, st)
        if o == lgd.AIPlayer and st == 'TECH_MECH_OrdersSmokeRounds' then
            return true
        end
        return orig_in_state(o, st)
    end
    lenv.PGGame.Get_Player_Currency = function()
        return 500
    end
    for i = 1, math.max(#lrefs.enemy_objs, #enemies) do
        lrefs.enemy_objs[i] = enemies[i]
    end
    lgd.Assets.DefensiveCompanies = {}
    lgd.Assets.OffensiveCompanies = {}
    for i = 1, (inf_count or 6) do
        local inf = { id = 910 + i, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 100, hp = 400 }
        lgd.Assets.DefensiveCompanies[i] = inf
        lgd.Assets.OffensiveCompanies[i] = inf
    end
    lgd.Assets.ARTILLERY_LIGHT =
        { { id = 951, owner = 1, kind = 'COMPANY_ARTY_GERMAN_FIELD_GUN_00', x = 0, y = 0 } }
    if with_heavy then
        lgd.Assets.ARTILLERY_HEAVY =
            { { id = 952, owner = 1, kind = 'COMPANY_ARTY_GERMAN_HOWITZER_00', x = 0, y = 0 } }
    end
    return lenv, lgd, lcalls, lrefs, lreceipts
end

local function move_infantry_y(gd, y)
    for i = 1, #gd.Assets.DefensiveCompanies do
        gd.Assets.DefensiveCompanies[i].y = y
    end
end

local function run_live_smoke_scenario(reject_smoke, forced_persona)
    local lenv, lgd, lcalls = make_late_smoke_env(
        forced_persona,
        { { id = 901, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 } },
        true
    )
    local orig_fire = lenv.PGServer.Use_Ability_Item_With_Target_Position
    lenv.PGServer.Use_Ability_Item_With_Target_Position = function(bat, ab, x, y, facing)
        if reject_smoke and string.find(tostring(ab), 'SMOKE', 1, true) then
            return false
        end
        return orig_fire(bat, ab, x, y, facing)
    end
    lenv.OffenseManager:Init(1, lgd)
    local smoke_fire_idx = nil
    local moves_on_smoke_tick = 0
    for tick = 1, 12 do
        if tick == 4 then
            move_infantry_y(lgd, 4200)
        end
        local prev_f, prev_m = #lcalls.fires, #lcalls.moves
        lenv.V2_BestAI_DefenseTick()
        if
            smoke_fire_idx == nil
            and #lcalls.fires > prev_f
            and string.find(tostring(lcalls.fires[#lcalls.fires].ab), 'SMOKE', 1, true)
        then
            smoke_fire_idx = #lcalls.fires
            moves_on_smoke_tick = #lcalls.moves - prev_m
        end
    end
    return lcalls, smoke_fire_idx, moves_on_smoke_tick
end

local function test_stage3b_chained_cp_clears_smoke_ttl()
    -- Two Control Points: CP2 has only a spotted company (recon_priority=9, so RECON_AXIS is skipped).
    -- When CP1 is captured while its 28-tick smoke TTL is active, axis_id switching to CP2 must clear smoke_until_tick.
    local lenv, lgd, lcalls, lrefs = make_late_smoke_env(nil, {
        { id = 961, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6500 },
        { id = 962, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 },
        { id = 963, owner = 2, kind = 'CAPTURE_POINT_ALLIED_02_000', x = 0, y = 14000 },
        { id = 964, owner = 2, kind = 'COMPANY_INF_ALLIED_00', x = 0, y = 14000 },
    }, false)
    lenv.OffenseManager:Init(1, lgd)
    local smoke_ys = {}
    for tick = 1, 18 do
        if tick == 4 then
            move_infantry_y(lgd, 4200)
        elseif tick == 9 then
            -- Capture CP1 + its trench; shift wave near CP2 while CP1's 28-tick smoke TTL would still be active.
            lrefs.enemy_objs[1] = lrefs.enemy_objs[3]
            lrefs.enemy_objs[2] = lrefs.enemy_objs[4]
            lrefs.enemy_objs[3] = nil
            lrefs.enemy_objs[4] = nil
            move_infantry_y(lgd, 7500)
        elseif tick == 13 then
            move_infantry_y(lgd, 11700)
        end
        local prev_f = #lcalls.fires
        lenv.V2_BestAI_DefenseTick()
        if
            #lcalls.fires > prev_f and string.find(tostring(lcalls.fires[#lcalls.fires].ab), 'SMOKE', 1, true)
        then
            smoke_ys[#smoke_ys + 1] = lcalls.fires[#lcalls.fires].y
        end
    end
    confirm(#smoke_ys == 2 and smoke_ys[1] < 6500 and smoke_ys[2] > 11700)
end

local function has_non_smoke_fire(fires)
    for i = 1, #fires do
        if not string.find(tostring(fires[i].ab), 'SMOKE', 1, true) then
            return true
        end
    end
    return false
end

local function count_smoke_fires(fires)
    local n = 0
    for i = 1, #fires do
        if string.find(tostring(fires[i].ab), 'SMOKE', 1, true) then
            n = n + 1
        end
    end
    return n
end

local function test_stage3b_live_smoke_ttl_and_wave_mass()
    local fail_calls = run_live_smoke_scenario(true, nil)
    confirm(has_non_smoke_fire(fail_calls.fires) == true)
    -- IRON_BASTION (rank-1 smoke preference) must also back off to HE on rejected smoke and never double-smoke.
    local bastion_fail = run_live_smoke_scenario(true, 'IRON_BASTION')
    confirm(has_non_smoke_fire(bastion_fail.fires) == true)
    local bastion_ok = run_live_smoke_scenario(false, 'IRON_BASTION')
    confirm(count_smoke_fires(bastion_ok.fires) == 1)

    local ok_calls, smoke_idx, moves_on_smoke = run_live_smoke_scenario(false, nil)
    confirm(smoke_idx ~= nil and moves_on_smoke >= 1)
    confirm(count_smoke_fires(ok_calls.fires) == 1)

    local env, gd = make_stage2_live_env()

    -- (3) #1 Force-scaled wave mass (max 12, reserve floor 4), tanks spearheading ahead of infantry,
    -- and wave-size-scaled call-off threshold (wave_cap=12 requires 8.4 losses, not 5.0).
    local st_big = AttackRule.step({}, {
        round = 0,
        payload = {
            era = 'late',
            hq_x = 0,
            hq_y = 0,
            wave_x = 0,
            wave_y = 500,
            supply = 300,
            ready_infantry = 18,
            ready_tanks = 3,
            ready_stormtroopers = 2,
            enemy_objects = {
                {
                    id = 50,
                    type_name = 'CAPTURE_POINT_ALLIED_01_000',
                    x = 0,
                    y = 4000,
                    visible = true,
                    scouted = true,
                },
            },
            assets = {},
        },
    }, AttackData)
    confirm(st_big.wave_launched == true and st_big.wave_cap == 12)
    -- 6.0 losses on a 12-company wave (< 8.4) does NOT prematurely abort; 9.0 losses (>= 8.4) DOES call off.
    local st_hold_on = AttackRule.step(st_big, {
        round = 0,
        payload = {
            era = 'late',
            hq_x = 0,
            hq_y = 0,
            wave_x = 0,
            wave_y = 1500,
            supply = 300,
            ready_infantry = 12,
            ready_tanks = 3,
            attack_losses = 6.0,
            enemy_objects = {
                {
                    id = 50,
                    type_name = 'CAPTURE_POINT_ALLIED_01_000',
                    x = 0,
                    y = 4000,
                    visible = true,
                    scouted = true,
                },
            },
            assets = {},
        },
    }, AttackData)
    confirm(st_hold_on.phase ~= 'HOLD_REBUILD')
    local st_abort = AttackRule.step(st_hold_on, {
        round = 0,
        payload = {
            era = 'late',
            hq_x = 0,
            hq_y = 0,
            wave_x = 0,
            wave_y = 1600,
            supply = 300,
            ready_infantry = 9,
            ready_tanks = 3,
            attack_losses = 3.0,
            enemy_objects = {
                {
                    id = 50,
                    type_name = 'CAPTURE_POINT_ALLIED_01_000',
                    x = 0,
                    y = 4000,
                    visible = true,
                    scouted = true,
                },
            },
            assets = {},
        },
    }, AttackData)
    confirm(st_abort.phase == 'HOLD_REBUILD' and st_abort.called_off == true)
    -- On a first stall tick, a 12-company wave keeps its 8.4 threshold instead of dropping to 5.0.
    st_hold_on.phase_ticks = AttackData.wave_stall_ticks
    local st_first_stall = AttackRule.step(st_hold_on, {
        round = 0,
        payload = {
            era = 'late',
            hq_x = 0,
            hq_y = 0,
            wave_x = 0,
            wave_y = 1500,
            supply = 300,
            ready_infantry = 12,
            ready_tanks = 3,
            attack_losses = 0,
            enemy_objects = {
                {
                    id = 50,
                    type_name = 'CAPTURE_POINT_ALLIED_01_000',
                    x = 0,
                    y = 4000,
                    visible = true,
                    scouted = true,
                },
            },
            assets = {},
        },
    }, AttackData)
    confirm(st_first_stall.phase ~= 'HOLD_REBUILD' and st_first_stall.stalled_waves == 1)

    -- Tanks spearhead execute_wave even when farther from axis than rear infantry.
    local far_tank = { id = 811, owner = 1, kind = 'COMPANY_TANK_GERMAN_M4', x = 0, y = 200, hp = 400 }
    local near_inf = {}
    for i = 1, 5 do
        near_inf[i] = { id = 820 + i, owner = 1, kind = 'COMPANY_INFANTRY_GERMAN', x = 0, y = 2000, hp = 400 }
    end
    local _, spear_ids = AttackAdapter.execute_wave(
        { game = env.PGGame, server = env.PGServer, data = gd, defense = Defense },
        { near_inf[1], near_inf[2], near_inf[3], near_inf[4], near_inf[5], far_tank },
        { id = 50, x = 0, y = 4000 },
        3,
        3,
        {},
        { x = 0, y = 0 },
        0.25
    )
    confirm(spear_ids[811] == true)
end

test_stock_passiveness_bug_fixes()
test_threat_based_hq_rebalance()
test_fog_honest_works_recon_and_prep_fire()
test_timing_and_supply_economy()
test_supply_economy_and_era_gates()
test_persona_fire_support_margin_and_mix()
test_three_era_matrix()
test_live_adapter_fog_gate_and_execution()
test_live_attack_assets_air_balloon_heavy_and_siege()
test_stage2_coordinate_attackers_wrapper()
test_stage2_live_wrappers_fallback_and_witness()
test_stage2_mid_battle_save_reload()
test_stage2_prep_fire_refusal_and_hq_scramble_isolation()
test_stage2_guards_and_stock_fallback()
test_p221a_french_woods_vanguard_move_and_artillery_takeover()
test_stage2_review_edge_cases_assets_rolling_and_stall_release()
test_p221b_phantom_hq_rejection_control_points_and_post_arrival_press()
test_stage3_calloff_hold_rebuild_and_ground_bought()
test_stage3_collapse_rebuild_max_and_stall_pullback()
test_stage3_role_target_matching_wounded_retreat_and_calloff_receipt()
local function step_attack_n(st, payload, n)
    for _ = 1, n do
        st = AttackRule.step(st, { round = 0, payload = payload }, AttackData)
    end
    return st
end

local function make_handover_fixture()
    local objs = {
        { id = 10, type_name = 'FIRING_TRENCH_ALLIED', x = 2900, y = -380, visible = true, scouted = true },
        {
            id = 20,
            type_name = 'CAPTURE_POINT_ALLIED_02_000',
            x = 6740,
            y = -1970,
            visible = true,
            scouted = true,
        },
        { id = 30, type_name = 'COMPANY_INF_ALLIED_00', x = -8500, y = -11500, visible = true },
    }
    local payload = {
        era = 'late',
        hq_x = 0,
        hq_y = 6000,
        wave_x = 2900,
        wave_y = -380,
        supply = 300,
        ready_infantry = 12,
        ready_tanks = 0,
        dmg_sig_hits = 0,
        attack_losses = 0,
        enemy_objects = objs,
        assets = {},
    }
    return objs, payload
end

local function test_stage3b_empty_trench_handover_to_cp()
    -- Empty non-CP firing trench hands on after 3 empty ticks -> nearest CP; active combat resets counter.
    local _, payload = make_handover_fixture()
    local st = {
        phase = 'ASSAULT',
        axis_id = 10,
        axis_x = 2900,
        axis_y = -380,
        axis_kind = 'FIRING_TRENCH',
        phase_ticks = 10,
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 10,
        empty_axis_ticks = 0,
    }
    st = step_attack_n(st, payload, 2)
    confirm(st.axis_id == 10 and st.empty_axis_ticks == 2 and st.handed_on == false)
    payload.dmg_sig_hits = 3
    st = step_attack_n(st, payload, 1)
    confirm(st.axis_id == 10 and st.empty_axis_ticks == 0)
    payload.dmg_sig_hits = 0
    st = step_attack_n(st, payload, 3)
    confirm(st.handed_on == true and st.axis_id == 20 and st.axis_kind == 'CONTROL_POINT')
    confirm(st.handed_from_kind == 'FIRING_TRENCH' and st.handed_to_kind == 'CONTROL_POINT')
    confirm(st.wave_launched == true and st.wave_arrived == false and st.wave_cap == 10)
end

local function test_stage3b_empty_cp_waits_then_tracks_defender()
    -- Empty Control Point waits empty_cp_ticks (15) for capture before handing on to nearest spotted defender.
    local objs, payload = make_handover_fixture()
    payload.wave_x, payload.wave_y = 6740, -1970
    payload.cleared_axis_ids = { [10] = true }
    local st = {
        phase = 'ASSAULT',
        axis_id = 20,
        axis_x = 6740,
        axis_y = -1970,
        axis_kind = 'CONTROL_POINT',
        phase_ticks = 5,
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 10,
        empty_axis_ticks = 0,
    }
    st = step_attack_n(st, payload, 5)
    confirm(st.axis_id == 20 and st.empty_axis_ticks == 5)
    st = step_attack_n(st, payload, 10)
    confirm(st.handed_on == true and st.axis_id == 30 and st.axis_kind == 'COMPANY')
    confirm(st.handed_from_kind == 'CONTROL_POINT' and st.handed_to_kind == 'COMPANY')
    objs[3].x, objs[3].y = -7200, -10800
    st = step_attack_n(st, payload, 1)
    confirm(st.axis_id == 30 and st.axis_x == -7200 and st.axis_y == -10800)
end

local function test_stage3b_handover_smoke_and_big_wave_receipts()
    -- Live V2_TESTAiStage2 receipts: atk_tgt_*, atk_axis_next, atk_from_*, atk_to_*, atk_fire_smoke, atk_wave_big.
    local lenv, lgd, _, lrefs, lreceipts = make_late_smoke_env(nil, {
        { id = 991, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 4000 },
        { id = 992, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6500 },
        { id = 993, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 },
    }, false, 14)
    lenv.OffenseManager:Init(1, lgd)
    for tick = 1, 16 do
        if tick == 4 then
            move_infantry_y(lgd, 4200)
        elseif tick == 9 then
            -- Capture CP 992 + trench 993 -> hands on to trench 991.
            lrefs.enemy_objs[2] = nil
            lrefs.enemy_objs[3] = nil
        end
        lenv.V2_BestAI_DefenseTick()
    end
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_tgt_cp'))
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_axis_next'))
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_from_cp'))
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_to_tr'))
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_fire_smoke'))
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_wave_big'))
    -- Capture handover (CP 992 disappeared) must NOT blacklist CP 992 in cleared_axis_ids.
    confirm(lenv.V2_BestAI_State.cleared_axis_ids[992] == nil)
end

local function test_stage3b_handover_safety_guards_and_valid()
    -- (1) Mid-march skirmish: wave_arrived == true while still far from distant objective MUST NOT hand off.
    local _, payload = make_handover_fixture()
    payload.wave_x, payload.wave_y = 0, 2000
    local distant = {
        phase = 'CLOSING',
        axis_id = 10,
        axis_x = 2900,
        axis_y = -380,
        axis_kind = 'FIRING_TRENCH',
        phase_ticks = 8,
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 10,
        empty_axis_ticks = 0,
    }
    distant = step_attack_n(distant, payload, 5)
    confirm(distant.axis_id == 10 and distant.empty_axis_ticks == 0 and distant.handed_on == false)

    -- (2) AttackRule.valid bounds/type checks for empty_axis_ticks and handover state fields.
    local good = {
        phase = 'CLOSING',
        phase_ticks = 4,
        empty_axis_ticks = 2,
        handed_on = true,
        empty_handover = true,
        handed_from_kind = 'FIRING_TRENCH',
        handed_to_kind = 'CONTROL_POINT',
    }
    confirm(AttackRule.valid(good, AttackData, 0, Util) == true)
    good.empty_axis_ticks = -1
    confirm(AttackRule.valid(good, AttackData, 0, Util) == false)
    good.empty_axis_ticks = 1.5
    confirm(AttackRule.valid(good, AttackData, 0, Util) == false)
    good.empty_axis_ticks = 1
    good.empty_handover = 'yes'
    confirm(AttackRule.valid(good, AttackData, 0, Util) == false)
end

local function test_stage3b_live_empty_handover_legacy_save_and_redirect()
    -- Live V2_BestAI_DefenseTick empty-axis handover: legacy save with cleared_axis_ids = nil must not crash,
    -- redirect fires immediately (bypassing throttle), wave_start_dist refreshes, and cleared_axis_ids records old id.
    local lenv, lgd, lcalls, _, lreceipts = make_late_smoke_env(nil, {
        { id = 995, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 4000 },
        { id = 996, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 9000 },
    }, false, 6)
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 4 do
        lenv.V2_BestAI_DefenseTick()
    end
    -- Move wave onto empty trench 995 and simulate loading a pre-patch save lacking cleared_axis_ids.
    move_infantry_y(lgd, 4000)
    lenv.V2_BestAI_State.cleared_axis_ids = nil
    local redirected_on_handover = false
    for _ = 1, 6 do
        local prev_m = #lcalls.moves
        local had_next = has_receipt(lreceipts, 'AI.V2_TEST2_atk_axis_next')
        lenv.V2_BestAI_DefenseTick()
        if not had_next and has_receipt(lreceipts, 'AI.V2_TEST2_atk_axis_next') then
            redirected_on_handover = (#lcalls.moves > prev_m) and (lcalls.moves[#lcalls.moves].y == 9000)
            break
        end
    end
    confirm(not has_receipt(lreceipts, 'AI.V2_TEST2_atk_fallback'))
    confirm(redirected_on_handover == true)
    confirm(lenv.V2_BestAI_State.cleared_axis_ids[995] == true)
    confirm(lenv.V2_BestAI_State.wave_start_dist == nil or lenv.V2_BestAI_State.wave_start_dist >= 4500)
end

local function make_p222c_engage_fixture()
    local enemy_trench = { id = 8100, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 4000 }
    local hidden_co = { id = 8101, owner = 2, kind = 'COMPANY_INF_FRENCH_00', x = 0, y = 2600, visible = false }
    local brush_co =
        { id = 8102, owner = 2, kind = 'COMPANY_INF_FRENCH_00', x = 0, y = 2700, visible = true, brush = true }
    local soldier_obj = { id = 8103, owner = 2, kind = 'UNIT_INF_FRENCH_00', x = 0, y = 2800, visible = true }
    local open_co = { id = 8104, owner = 2, kind = 'COMPANY_INF_FRENCH_00', x = 0, y = 3400, visible = true }
    local entrenched_co = {
        id = 8105,
        owner = 2,
        kind = 'COMPANY_INF_FRENCH_00',
        x = 0,
        y = 4000,
        visible = true,
        trench = enemy_trench,
    }
    local human_objs = { hidden_co, brush_co, soldier_obj, open_co, entrenched_co }
    local log = { attacks = {}, storms = {}, moves = {}, can_see_players = {} }
    local mock_game = {
        Get_Object_ID = function(o)
            return o and o.id or nil
        end,
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Is_Object_In_State = function(o, st)
            return st == 'IsInBrush' and o.brush == true
        end,
        Get_Object_Type_Name = function(o)
            return o and o.kind or ''
        end,
        Get_Object_X = function(o)
            return o and o.x or nil
        end,
        Get_Object_Y = function(o)
            return o and o.y or nil
        end,
        Get_Object_Position = function(o)
            return o.x, o.y
        end,
        Get_Company_Health = function(o)
            return o.hp or 225, 225
        end,
        Get_Trench_Occupied_By_Company = function(o)
            return o and o.trench or nil
        end,
        Create_ObjectSet = function()
            return {}
        end,
        Collect_Player_Objects = function(set, player)
            if player == 2 then
                for i = 1, #human_objs do
                    set[i] = human_objs[i]
                end
            end
            return true
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
    }
    local mock_server = {
        Can_See_Position = function(player, x, y)
            log.can_see_players[#log.can_see_players + 1] = player
            if player ~= 1 then
                return false
            end
            for i = 1, #human_objs do
                if human_objs[i].x == x and human_objs[i].y == y then
                    return human_objs[i].visible == true
                end
            end
            return false
        end,
        Order_Company_With_Target_Object = function(co, order, tgt)
            log.attacks[#log.attacks + 1] = { co = co.id, order = order, tgt = tgt.id }
            return true
        end,
        Order_Company_Garrison_Trench = function(co, tr)
            log.storms[#log.storms + 1] = { co = co.id, tr = tr.id }
            return true
        end,
        Order_Company_With_Target_Position = function(co, order, x, y)
            log.moves[#log.moves + 1] = { co = co.id, order = order, x = x, y = y }
            return true
        end,
    }
    local hq_tr = { id = 8000, owner = 1, kind = 'TRENCH_HQ', x = 0, y = 0 }
    local ctx = {
        game = mock_game,
        server = mock_server,
        data = {
            AIPlayer = 1,
            HumanPlayer = 2,
            SpottedEnemyCompanies = {},
            EnemyForces = {},
            MyHQTrench = hq_tr,
        },
        defense = Defense,
    }
    return ctx, log, enemy_trench, hq_tr
end

local function test_p222c_combat_engage_storm_and_fog()
    -- (1) Fog honesty + real engagement when SpottedEnemyCompanies == {} + individual UNIT_INF ignored +
    -- close-assault trench storming vs flamethrower standoff.
    local ctx, log = make_p222c_engage_fixture()
    local attacks, storms, moves, can_see_players = log.attacks, log.storms, log.moves, log.can_see_players
    local vis = AttackAdapter.collect_visible_enemy_refs(ctx)
    confirm(#vis == 2)
    for i = 1, #can_see_players do
        confirm(can_see_players[i] == 1)
    end
    for i = 1, #vis do
        confirm(vis[i].ref.id ~= 8101 and vis[i].ref.id ~= 8102 and vis[i].ref.id ~= 8103)
    end

    -- Mid-range infantry at y=1000 (2400u from open_co) engages with Attack (outside old 1400u, inside 2800u);
    -- close regular infantry at y=3800 (200u from entrenched_co at y=4000) storms enemy_trench;
    -- close flamethrower at y=3800 attacks entrenched_co without storming.
    local mid_inf = { id = 7001, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 1000, hp = 225 }
    local close_inf = { id = 7002, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 3800, hp = 225 }
    local close_flame =
        { id = 7003, owner = 1, kind = 'COMPANY_INF_FLAMETHROWER_00', x = 0, y = 3800, hp = 225 }
    local sent, _, engaged, stormed = AttackAdapter.execute_wave(
        ctx,
        { mid_inf, close_inf, close_flame },
        { id = 8100, x = 0, y = 4000, kind = 'FIRING_TRENCH' },
        3,
        6,
        vis,
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent == 3 and engaged == 3 and stormed == 1)
    confirm(#storms == 1 and storms[1].co == 7002 and storms[1].tr == 8100)
    confirm(#attacks == 2 and #moves == 0)
end

local function test_p222c_melee_guard_and_pullback()
    local ctx, log, enemy_trench, hq_tr = make_p222c_engage_fixture()
    local mock_server = ctx.server
    local vis = AttackAdapter.collect_visible_enemy_refs(ctx)

    -- Already-occupying melee attacker inside enemy_trench MUST NOT be ungarrisoned or re-ordered on refresh.
    local ungarrisons = 0
    mock_server.Order_Company_Ungarrison = function()
        ungarrisons = ungarrisons + 1
        return true
    end
    log.storms = {}
    local melee_inf = {
        id = 7006,
        owner = 1,
        kind = 'COMPANY_INF_GERMAN_00',
        x = 0,
        y = 4000,
        hp = 225,
        trench = enemy_trench,
    }
    local s_m, _, eng_m, stm_m = AttackAdapter.execute_wave(
        ctx,
        { melee_inf },
        { id = 8100, x = 0, y = 4000, kind = 'FIRING_TRENCH' },
        1,
        3,
        vis,
        { x = 0, y = 0 },
        0.25
    )
    confirm(s_m == 1 and eng_m == 1 and stm_m == 1 and ungarrisons == 0 and #log.storms == 0)

    -- (2) Sustained HOLD_REBUILD pullback pulls both active_ids and forward-exposed survivors toward HQ/MyHQTrench.
    log.storms = {}
    local exposed = { id = 7004, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 3000, hp = 200 }
    local rear_safe =
        { id = 7005, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 200, hp = 225, trench = hq_tr }
    local pulled = AttackAdapter.execute_call_off_hold(
        ctx,
        { hq_x = 0, hq_y = 0, infantry = { exposed, rear_safe }, tanks = {} },
        {},
        { x = 0, y = 4000 }
    )
    confirm(pulled == 1 and #log.storms == 1 and log.storms[1].co == 7004 and log.storms[1].tr == 8000)
end

local function confirm_call_off(st, reason, losses, thr)
    confirm(st.phase == 'HOLD_REBUILD')
    confirm(st.call_off_reason == reason)
    confirm(math.abs((st.call_off_losses or -1) - losses) < 0.01)
    confirm(math.abs((st.call_off_threshold or -1) - thr) < 0.01)
end

local function confirm_no_callback_calloff(lenv, lreceipts)
    lenv.V2_BestAI_DefenseTick()
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_dmg_sig'))
    confirm(not has_receipt(lreceipts, 'AI.V2_TEST2_atk_called_off'))
    confirm(not has_receipt(lreceipts, 'AI.V2_TEST2_atk_co_loss'))
    confirm((lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data.axis_losses or 0) == 0)
end

local function test_p222c_calloff_reasons_and_nil_hp_guard()
    -- (3) call_off_reason branches ('loss', 'stall', 'collapse') + M.valid check.
    confirm(AttackRule.valid({ phase = 'HOLD_REBUILD', call_off_reason = 'loss' }, AttackData, 0, Util) == true)
    confirm(
        AttackRule.valid({ phase = 'HOLD_REBUILD', call_off_reason = 'stall' }, AttackData, 0, Util) == true
    )
    confirm(
        AttackRule.valid({ phase = 'HOLD_REBUILD', call_off_reason = 'collapse' }, AttackData, 0, Util) == true
    )
    confirm(
        AttackRule.valid({ phase = 'HOLD_REBUILD', call_off_reason = 'bogus' }, AttackData, 0, Util) == false
    )

    local base_p = {
        era = 'mid',
        hq_x = 0,
        hq_y = 0,
        wave_x = 0,
        wave_y = 1500,
        supply = 300,
        ready_infantry = 6,
        ready_tanks = 0,
        attack_losses = 6.0,
        enemy_objects = { { id = 8100, type_name = 'FIRING_TRENCH_ALLIED', x = 0, y = 6000, visible = true } },
        assets = {},
    }
    local st_loss = step_attack_n({
        phase = 'CLOSING',
        axis_id = 8100,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'FIRING_TRENCH',
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 6,
        axis_losses = 0,
    }, base_p, 1)
    confirm_call_off(st_loss, 'loss', 6.0, 5.0)
    -- Reason, losses, and threshold persist across HOLD_REBUILD ticks.
    st_loss = step_attack_n(st_loss, base_p, 1)
    confirm_call_off(st_loss, 'loss', 6.0, 5.0)

    -- Scaled wave_cap=12 raises loss call-off threshold to 12 * 0.70 = 8.4.
    base_p.attack_losses = 8.5
    local st_big = step_attack_n({
        phase = 'CLOSING',
        axis_id = 8100,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'FIRING_TRENCH',
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 12,
        axis_losses = 0,
    }, base_p, 1)
    confirm_call_off(st_big, 'loss', 8.5, 8.4)

    base_p.attack_losses = 0
    base_p.ready_infantry = 1
    local st_col = step_attack_n({
        phase = 'ASSAULT',
        axis_id = 8100,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'FIRING_TRENCH',
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 6,
        axis_losses = 3.0,
    }, base_p, 1)
    confirm_call_off(st_col, 'collapse', 3.0, 2.5)

    base_p.ready_infantry = 6
    local st_stall = step_attack_n({
        phase = 'CLOSING',
        phase_ticks = 60,
        axis_id = 8100,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'FIRING_TRENCH',
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 6,
        stalled_waves = 1,
    }, base_p, 1)
    confirm_call_off(st_stall, 'stall', 0, 2)
end

local function test_p222c_nil_hp_and_destroyed_company_live()
    -- (4) Live Stage 2 tick: 25 nil-HP ObjectHealthChanged callbacks MUST NOT trigger premature atk_called_off.
    local lenv, lgd, _, _, lreceipts = make_late_smoke_env(nil, {
        { id = 8201, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6500 },
        { id = 8202, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 },
    }, false, 8)
    local def_list = {}
    for i = 1, #lgd.Assets.DefensiveCompanies do
        def_list[i] = lgd.Assets.DefensiveCompanies[i]
    end
    lgd.Assets.DefensiveCompanies = {
        GetObjects = function()
            return def_list
        end,
    }
    lenv.PGGame.Get_Object_By_ID = nil
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 5 do
        lenv.V2_BestAI_DefenseTick()
    end
    for _ = 1, 25 do
        Defense.record_damage_event(
            lenv.PGGame,
            lgd,
            lenv.V2_BestAI_State.pending_damage,
            { Object = def_list[1] },
            nil,
            nil,
            {},
            lenv.V2_BestAI_State.dmg_peaks
        )
    end
    confirm_no_callback_calloff(lenv, lreceipts)

    -- (5) Attack-mode live tick with PGGame.Get_Object_By_ID == nil detects a destroyed company between ticks
    -- via cached HOST.company_refs (proving reset_stalled_wave_state does NOT wipe HOST.company_refs).
    local dead_co = def_list[1]
    dead_co.dead = true
    table.remove(def_list, 1)
    table.remove(lgd.Assets.OffensiveCompanies, 1)
    local orig_in_state = lenv.PGGame.Is_Object_In_State
    lenv.PGGame.Is_Object_In_State = function(o, st)
        if o == dead_co and st == 'Dead' then
            return true
        end
        return orig_in_state(o, st)
    end
    lenv.V2_BestAI_DefenseTick()
    local atk_slot = lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(type(atk_slot) == 'table' and (atk_slot.axis_losses or 0) >= 0.99)
end

local function make_stage2_witness(lenv)
    local w_mod = load_mod((arg[1] and (arg[1] .. 'AI/') or 'tools/lua/') .. 'V2_TESTAiStage2.lua', lenv)
    local emitted = {}
    local w = w_mod.create(function(name)
        emitted[name] = true
        return true
    end)
    return w, emitted
end

local function test_p222c_stall_pullback_and_witness_receipts()
    -- (1) Stall-triggered HOLD_REBUILD preserves last_axis_x/y across reset_stalled_wave_state so follow-up
    -- sustained pullback ticks (hold_ticks == 5) still pull forward-exposed survivors toward HQ.
    local lenv, lgd, lcalls = make_late_smoke_env(nil, {
        { id = 8301, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6500 },
        { id = 8302, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 },
    }, false, 6)
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 5 do
        lenv.V2_BestAI_DefenseTick()
    end
    move_infantry_y(lgd, 4800)
    local slot = lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    slot.wave_launched = true
    slot.wave_arrived = false
    slot.phase_ticks = 60
    slot.stalled_waves = 1
    local logs = {}
    lenv.PGServer.Console_Log = function(msg)
        logs[#logs + 1] = tostring(msg)
    end
    lenv.V2_BestAI_DefenseTick()
    confirm(lenv.V2_BestAI_State.last_axis_x == 0 and lenv.V2_BestAI_State.last_axis_y == 6500)
    confirm(#logs >= 1 and string.find(logs[1], 'V2_CALL_OFF reason=stall loss=', 1, true) ~= nil)
    confirm(string.find(logs[1], 'thr=2.00 hp=', 1, true) ~= nil)
    -- Advance to hold_ticks == 5 (where active_wave_ids is empty and pullback relies on last_axis_x/y).
    for _ = 2, 4 do
        lenv.V2_BestAI_DefenseTick()
    end
    local prev_moves = #lcalls.moves
    lenv.V2_BestAI_DefenseTick()
    confirm(#lcalls.moves > prev_moves)

    -- (2) Positive assertions that V2_TESTAiStage2.create emits all five new witness receipts.
    local w, emitted = make_stage2_witness(lenv)
    w.on_attack_decision(
        {},
        { axis_x = 0, axis_y = 6500, axis_kind = 'CONTROL_POINT' },
        { executed = true, engaged = 2, stormed = 1 },
        5
    )
    -- Non-loss call-offs (stall/collapse) must NOT emit atk_thr_05/atk_thr_08 (which belong strictly to loss).
    w.on_attack_decision(
        {},
        { called_off = true, call_off_reason = 'stall', call_off_losses = 1.0, call_off_threshold = 2.0 },
        {},
        6
    )
    w.on_attack_decision(
        {},
        { called_off = true, call_off_reason = 'collapse', call_off_losses = 2.5, call_off_threshold = 2.0 },
        {},
        7
    )
    confirm(emitted['AI.V2_TEST2_atk_thr_05'] == nil and emitted['AI.V2_TEST2_atk_thr_08'] == nil)
    local logged = {}
    local mock_srv = {
        Console_Log = function(line)
            logged[#logged + 1] = line
        end,
    }
    local loss_payload =
        { polled_hp = { [101] = 90, [102] = 225 }, polled_peak_hp = { [101] = 225, [102] = 225 } }
    local loss_st = {
        called_off = true,
        call_off_reason = 'loss',
        call_off_losses = 8.5,
        call_off_threshold = 8.4,
        hold_ticks = 1,
    }
    w.on_attack_decision(loss_payload, loss_st, {}, 8, mock_srv)
    -- Subsequent HOLD_REBUILD ticks (hold_ticks > 1) must not spam duplicate V2_CALL_OFF lines.
    loss_st.hold_ticks = 2
    w.on_attack_decision(loss_payload, loss_st, {}, 9, mock_srv)
    confirm(#logged == 1 and logged[1] == 'V2_CALL_OFF reason=loss loss=8.50 thr=8.40 hp=101:0.40,102:1.00')
    w.on_attack_decision(
        {},
        { called_off = true, call_off_reason = 'loss', call_off_losses = 5.2, call_off_threshold = 5.0 },
        {},
        10
    )
    confirm(emitted['AI.V2_TEST2_atk_eng_obj'] == true)
    confirm(emitted['AI.V2_TEST2_atk_storm'] == true)
    confirm(emitted['AI.V2_TEST2_atk_co_loss'] == true)
    confirm(emitted['AI.V2_TEST2_atk_co_stll'] == true)
    confirm(emitted['AI.V2_TEST2_atk_co_col'] == true)
    confirm(emitted['AI.V2_TEST2_atk_col_08'] == true)
    confirm(emitted['AI.V2_TEST2_atk_col_00'] == true)
    confirm(emitted['AI.V2_TEST2_atk_col_02'] == true)
    confirm(emitted['AI.V2_TEST2_atk_col_05'] == true)
    confirm(emitted['AI.V2_TEST2_atk_thr_08'] == true)
    confirm(emitted['AI.V2_TEST2_atk_thr_05'] == true)
end

local function test_p223b_soldier_scale_and_long_range_flank_engage()
    -- (1) P223b regression: 46 per-soldier ObjectHealthChanged callbacks (OldHealth=6 -> NewHealth=0)
    -- on ONE advancing Jaeger company MUST NOT trigger premature atk_co_loss (polled HP only -> 0 loss).
    local lenv, lgd, _, _, lreceipts = make_late_smoke_env(nil, {
        { id = 8401, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6500 },
        { id = 8402, owner = 2, kind = 'FIRING_TRENCH_ALLIED', x = 0, y = 6500 },
    }, false, 12)
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 5 do
        lenv.V2_BestAI_DefenseTick()
    end
    local jaeger = lgd.Assets.DefensiveCompanies[1]
    for _ = 1, 46 do
        lenv.V2_BestAI_ObjectDamaged({ Object = jaeger, OldHealth = 6.0, NewHealth = 0.0 }, { object = jaeger })
    end
    confirm_no_callback_calloff(lenv, lreceipts)

    -- (2) Combat engagement range (4200u) + off-axis self-defense (3500u): infantry at y=200 engages a visible
    -- defender at y=4000 (3800u, outside old 2800u) and also shoots back at a flanking defender 5000u off-axis
    -- when within 3500u of the company (while still preferring on-axis defenders when both are in range).
    local ctx, log = make_p222c_engage_fixture()
    local far_axis_co =
        { id = 8410, owner = 2, kind = 'COMPANY_INF_BRITISH_00', x = 0, y = 4000, visible = true }
    local flank_co =
        { id = 8411, owner = 2, kind = 'COMPANY_INF_BRITISH_00', x = 5000, y = 4000, visible = true }
    local vis_long = {
        { ref = far_axis_co, x = 0, y = 4000, is_tank = false, is_turret = false },
    }
    local long_inf = { id = 7401, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 0, y = 200, hp = 225 }
    local sent_l, _, eng_l = AttackAdapter.execute_wave(
        ctx,
        { long_inf },
        { id = 8100, x = 0, y = 4000, kind = 'FIRING_TRENCH' },
        1,
        3,
        vis_long,
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent_l == 1 and eng_l == 1 and #log.attacks == 1 and log.attacks[1].tgt == 8410)

    log.attacks = {}
    local vis_flank = {
        { ref = flank_co, x = 5000, y = 4000, is_tank = false, is_turret = false },
    }
    local flank_inf = { id = 7402, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 5000, y = 800, hp = 225 }
    local sent_f, _, eng_f = AttackAdapter.execute_wave(
        ctx,
        { flank_inf },
        { id = 8100, x = 0, y = 4000, kind = 'FIRING_TRENCH' },
        1,
        3,
        vis_flank,
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent_f == 1 and eng_f == 1 and #log.attacks == 1 and log.attacks[1].tgt == 8411)
end

local function test_p223c_util_copy_budget_and_slot_disabled_fallback()
    -- (1) P223c regression: 150 enemy objects (60 unused TRENCH_CONNECTOR + 60 works + 30 spotted companies)
    -- plus 20 AI companies MUST stay well under V2/Util.lua's 2048-node util.copy budget (zero slot disable).
    local enemies = Mocks.late_war_enemy_crowd()
    local lenv, lgd, _, _, lreceipts = make_late_smoke_env(nil, enemies, false, 20)
    local def_list = lgd.Assets.DefensiveCompanies
    lgd.Assets.DefensiveCompanies = {
        GetObjects = function()
            return def_list
        end,
    }
    local live_w, live_emitted = make_stage2_witness(lenv)
    local seen_polled_hp, seen_polled_peak = false, false
    lenv.V2_BestAI_AttachWitness({
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_attack = true,
        on_attack_decision = function(payload, st, exec, ticks, srv)
            if type(payload) == 'table' and type(payload.polled_hp) == 'table' and next(payload.polled_hp) then
                seen_polled_hp = true
            end
            if
                type(payload) == 'table'
                and type(payload.polled_peak_hp) == 'table'
                and next(payload.polled_peak_hp)
            then
                seen_polled_peak = true
            end
            live_w.on_attack_decision(payload, st, exec, ticks, srv)
        end,
        on_attack_fallback = function()
            lreceipts[#lreceipts + 1] = 'AI.V2_TEST2_atk_fallback'
        end,
    })
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 12 do
        lenv.V2_BestAI_DefenseTick()
    end
    local atk_slot = lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack
    confirm(atk_slot ~= nil and atk_slot.disabled ~= true)
    confirm(seen_polled_hp == true and seen_polled_peak == true)
    confirm(not has_receipt(lreceipts, 'AI.V2_TEST2_atk_fallback'))
    confirm(live_emitted['AI.V2_TEST2_atk_cpy_90'] == nil)
    confirm(atk_slot.data.wave_launched == true)

    -- (2) Copy-budget high-water receipts fire at 50%/75%/90% of V2/Util.lua's 2048-node cap.
    local w, emitted = make_stage2_witness(lenv)
    local big = {}
    for i = 1, 512 do
        big[i] = i
    end
    w.on_attack_decision({ enemy_objects = big }, {}, {}, 1)
    confirm(emitted['AI.V2_TEST2_atk_cpy_50'] == true and emitted['AI.V2_TEST2_atk_cpy_75'] == nil)
    for i = 513, 930 do
        big[i] = i
    end
    w.on_attack_decision({ enemy_objects = big }, {}, {}, 2)
    confirm(emitted['AI.V2_TEST2_atk_cpy_75'] == true and emitted['AI.V2_TEST2_atk_cpy_90'] == true)

    -- (3) If V2/Core ever disables enemy_commander_attack during dispatch, run_attack_tick_body MUST
    -- loudly emit atk_fallback instead of silently handing off to stock AI.
    atk_slot.data.phase = 'HOLD_REBUILD'
    atk_slot.data.hold_ticks = 1
    atk_slot.data.call_off_reason = 'bogus_force_disable'
    lenv.V2_BestAI_DefenseTick()
    confirm(lenv.V2_BestAI_State.attack_fallback == true)
    confirm(has_receipt(lreceipts, 'AI.V2_TEST2_atk_fallback'))
end

local function boot_shared_attack_world(enemies, company_count)
    local world = Mocks.new_tactical_world({
        offensive = true,
        supply = 3000,
        hq = { id = 7000, owner = 1, kind = 'TRENCH_HQ_GERMAN', x = 0, y = 0 },
        attack_targets = { enemies[1] },
    })
    world.add_object(world.data.MyHQTrench, 'trench')
    for i = 1, (company_count or 12) do
        world.add_object({
            id = 7100 + i,
            owner = 1,
            kind = 'COMPANY_INF_GERMAN_00',
            x = (i - 6) * 120,
            y = 1800,
            hp = 1.0,
        }, 'ai_company')
    end
    for i = 1, #enemies do
        world.add_object(enemies[i], 'enemy')
    end
    local env = make_env()
    Mocks.bind_tactical_env(env, world, function(name)
        return load_mod(root_lua .. string.gsub(name, '%.', '/') .. '.lua', env)
    end)
    load_mod(root_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    return env, world
end

local function assert_shared_server_order_contracts(world, lead)
    -- Verify build-17044257 (co, action, x, y) move signature & 5-arg ability facing capture.
    world.server.Order_Company_With_Target_Position(lead, 'MoveToLocation', 120, 340)
    local mv = world.orders.moves[#world.orders.moves]
    confirm(mv ~= nil and mv.id == lead.id and mv.action == 'MoveToLocation' and mv.x == 120 and mv.y == 340)
    world.server.Use_Ability_Item_With_Target_Position(nil, 'ROLLING', 100, 200, 90)
    local ab = world.orders.abilities[#world.orders.abilities]
    confirm(ab ~= nil and ab.ability == 'ROLLING' and ab.x == 100 and ab.y == 200 and ab.facing == 90)
end

local function test_engine_contract_p222c_p223b_p223c_via_shared_mocks()
    -- P222c + P223b: empty SpottedEnemyCompanies, absent PGGame.Get_Object_By_ID, IsInBrush == nil,
    -- nil-HP callbacks, and 46 per-soldier 6->0 ObjectHealthChanged callbacks.
    local enemy_cp = { id = 8601, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 4200 }
    local enemy_inf = { id = 8602, owner = 2, kind = 'COMPANY_INF_BRITISH_00', x = 0, y = 4000, hp = 1.0 }
    local env, world = boot_shared_attack_world({ enemy_cp, enemy_inf }, 12)
    confirm(world.game.Get_Object_By_ID == nil)
    confirm(world.game.Is_Object_In_State(enemy_inf, 'IsInBrush') == nil)
    confirm(next(world.data.SpottedEnemyCompanies) == nil)

    -- P222c: visible defender discovered from EnemyForces/Collect_Player_Objects triggers Attack.
    local ctx = {
        game = world.game,
        server = world.server,
        data = world.data,
        defense = Defense,
        attack_rule = AttackRule,
    }
    local vis = AttackAdapter.collect_visible_enemy_refs(ctx)
    confirm(#vis >= 1)
    local sent, _, engaged = AttackAdapter.execute_wave(
        ctx,
        { world.ai_companies[1] },
        { id = 8601, x = 0, y = 4200, kind = 'CONTROL_POINT' },
        1,
        3,
        vis,
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent == 1 and engaged == 1 and #world.orders.attacks == 1)

    -- P222c nil-HP callbacks + P223b 46 per-soldier 6->0 callbacks must NOT call off wave prematurely.
    env.OffenseManager:Init(1, world.data)
    for _ = 1, 5 do
        env.V2_BestAI_DefenseTick()
    end
    local lead = world.ai_companies[1]
    local nil_fired = world.emit_nil_hp_hits(lead, 25)
    local death_fired = world.emit_soldier_deaths(lead, 46, 6.0)
    confirm(nil_fired == 25 and death_fired == 46)
    lead.hp = 0.80
    env.V2_BestAI_DefenseTick()
    local atk = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(env.V2_BestAI_State.attack_fallback ~= true and atk.wave_launched == true)
    confirm(atk.called_off ~= true and atk.phase ~= 'HOLD_REBUILD')
    assert_shared_server_order_contracts(world, lead)

    -- P223c: 251-object Late-War crowd routed through real V2/Core + V2/Util 2048-node budget never disables slot.
    local crowd_env, _ = boot_shared_attack_world(Mocks.late_war_enemy_crowd(), 20)
    crowd_env.OffenseManager:Init(1, crowd_env.AIData)
    for _ = 1, 12 do
        crowd_env.V2_BestAI_DefenseTick()
    end
    local crowd_slot = crowd_env.V2_BestAI_StoreRoot().slots.enemy_commander_attack
    confirm(crowd_slot ~= nil and crowd_slot.disabled ~= true)
    confirm(crowd_env.V2_BestAI_State.attack_fallback ~= true)
end

test_stage3b_pruned_136_wave_mass_smoke_and_cp_priority()
test_stage3b_live_smoke_ttl_and_wave_mass()
test_stage3b_chained_cp_clears_smoke_ttl()
test_stage3b_empty_trench_handover_to_cp()
test_stage3b_empty_cp_waits_then_tracks_defender()
test_stage3b_handover_smoke_and_big_wave_receipts()
test_stage3b_handover_safety_guards_and_valid()
test_stage3b_live_empty_handover_legacy_save_and_redirect()
test_p222c_combat_engage_storm_and_fog()
test_p222c_melee_guard_and_pullback()
test_p222c_calloff_reasons_and_nil_hp_guard()
test_p222c_nil_hp_and_destroyed_company_live()
test_p222c_stall_pullback_and_witness_receipts()
test_p223b_soldier_scale_and_long_range_flank_engage()
test_p223c_util_copy_budget_and_slot_disabled_fallback()
test_engine_contract_p222c_p223b_p223c_via_shared_mocks()

local function test_patch01_arty_target_filter()
    local k1, r1 = AttackRule.classify_object('COMPANY_ARTY_ALLIED_00')
    local k2, r2 = AttackRule.classify_object('ARTILLERY_BATTERY_GERMAN_01')
    confirm(k1 == nil and r1 == false and k2 == nil and r2 == false)
    local works, spotted = AttackRule.filter_fog_legal({
        { id = 1, type_name = 'COMPANY_ARTY_ALLIED_00', x = 0, y = 8000, visible = true },
        { id = 2, type_name = 'COMPANY_INF_ALLIED_00', x = 0, y = 6000, visible = true },
    })
    confirm(#works == 0 and #spotted == 1 and spotted[1].id == 2)
    -- Also verify V2_AI_Attack.collect_visible_enemy_refs excludes visible enemy artillery.
    local arty_ref = { id = 11, name = 'COMPANY_ARTY_ALLIED_00', x = 0, y = 7000 }
    local inf_ref = { id = 12, name = 'COMPANY_INF_ALLIED_00', x = 0, y = 6000 }
    local set_items = { arty_ref, inf_ref }
    local refs = AttackAdapter.collect_visible_enemy_refs({
        game = {
            Create_ObjectSet = function()
                return set_items
            end,
            Collect_Player_Objects = function() end,
            ObjectSet_Values = function(s)
                local idx = 0
                return function()
                    idx = idx + 1
                    return s[idx]
                end
            end,
            Is_Object_Valid = function()
                return true
            end,
            Get_Object_ID = function(o)
                return o.id
            end,
            Get_Object_Owner_Player = function()
                return 2
            end,
            Get_Object_Type_Name = function(o)
                return o.name
            end,
            Get_Object_X = function(o)
                return o.x
            end,
            Get_Object_Y = function(o)
                return o.y
            end,
            Get_Object_Position = function(o)
                return { X = o.x, Y = o.y }
            end,
        },
        server = {
            Can_See_Position = function()
                return true
            end,
        },
        defense = Defense,
        data = { AIPlayer = 1, HumanPlayer = 2 },
    })
    confirm(#refs == 1 and refs[1].ref == inf_ref)
end

test_patch01_arty_target_filter()

local function test_patch04_failed_axis_memory_and_fort_penalty()
    local works = {
        { id = 9201, kind = 'CONTROL_POINT', x = -2000, y = 5000 },
        { id = 9202, kind = 'CONTROL_POINT', x = 2000, y = 5500 },
        { id = 9203, kind = 'WIRE', x = -2000, y = 4800 },
        { id = 9204, kind = 'SPUR_MG_CONCRETE', x = -2000, y = 5100 },
    }
    local ax_fort = AttackRule.plan_axis(AttackData, works, 0, 0, {}, nil, nil)
    confirm(ax_fort ~= nil and ax_fort.id == 9202)
    local ax_mem = AttackRule.plan_axis(AttackData, {
        { id = 9201, kind = 'CONTROL_POINT', x = -2000, y = 5000 },
        { id = 9202, kind = 'CONTROL_POINT', x = 2000, y = 5500 },
    }, 0, 0, {}, nil, 9201)
    confirm(ax_mem ~= nil and ax_mem.id == 9202)
    confirm(AttackRule.valid({ phase = 'HOLD_REBUILD', failed_axis_id = 9201 }, AttackData, 0, Util) == true)
end

local function test_patch03_picket_call_off()
    local picket_p = {
        era = 'mid',
        hq_x = 0,
        hq_y = 0,
        wave_x = 0,
        wave_y = 3000,
        supply = 300,
        ready_infantry = 6,
        attack_losses = 0,
        enemy_objects = {
            { id = 9101, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6000, visible = false },
            { id = 9102, type_name = 'COMPANY_INF_ALLIED_00', x = 0, y = 3100, visible = true },
        },
        assets = {},
    }
    local st1 = step_attack_n({
        phase = 'CLOSING',
        axis_id = 9101,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'CONTROL_POINT',
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 6,
        axis_losses = 0,
    }, picket_p, 1)
    confirm(st1.wave_arrived == false and st1.phase == 'CLOSING')
    picket_p.attack_losses = 5.5
    local st2 = step_attack_n(st1, picket_p, 1)
    confirm(st2.phase == 'HOLD_REBUILD' and st2.call_off_reason == 'loss')

    -- Post-arrival 1.5x call-off threshold: once wave_arrived == true, 6.0 losses (above 5.0 base
    -- but below 7.5 = 1.5x) MUST stay pressing the assault; 7.6 losses (>= 7.5) MUST call off.
    local arrived_p = {
        era = 'mid',
        hq_x = 0,
        hq_y = 0,
        wave_x = 0,
        wave_y = 5800,
        supply = 300,
        ready_infantry = 6,
        attack_losses = 6.0,
        enemy_objects = {
            { id = 9101, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6000, visible = false },
            { id = 9102, type_name = 'COMPANY_INF_ALLIED_00', x = 0, y = 5900, visible = true },
        },
        assets = {},
    }
    local st_arr = step_attack_n({
        phase = 'ASSAULT',
        axis_id = 9101,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'CONTROL_POINT',
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 6,
        axis_losses = 0,
    }, arrived_p, 1)
    confirm(st_arr.phase == 'ASSAULT' and st_arr.called_off == false)
    arrived_p.attack_losses = 1.6
    local st_arr_co = step_attack_n(st_arr, arrived_p, 1)
    confirm(st_arr_co.phase == 'HOLD_REBUILD' and st_arr_co.call_off_reason == 'loss')
end

local function test_patch02_shattered_infantry_release()
    local retreated, moved = 0, 0
    local c_ok = { id = 1, hp = 0.80, x = 0, y = 1000 }
    local c_sh = { id = 2, hp = 0.15, x = 0, y = 1200 }
    local ctx = {
        game = {
            Get_Object_ID = function(o)
                return o.id
            end,
            Get_Object_X = function(o)
                return o.x
            end,
            Get_Object_Y = function(o)
                return o.y
            end,
            Get_Object_Type_Name = function()
                return 'COMPANY_INF_GERMAN_00'
            end,
            Get_Company_Health = function(o)
                return o.hp
            end,
            Get_Company_Max_Health = function()
                return 1.0
            end,
        },
        server = {
            Retreat_Company = function(o)
                confirm(o.id == 2)
                retreated = retreated + 1
            end,
            Order_Company_With_Target_Position = function()
                moved = moved + 1
                return true
            end,
        },
        data = {},
        defense = {
            target_pos = function(_, o)
                return o.x, o.y
            end,
        },
    }
    confirm(AttackAdapter.count_healthy_infantry(ctx, { infantry = { c_ok, c_sh } }, 0.25) == 1)
    local sent = AttackAdapter.execute_wave(
        ctx,
        { c_ok, c_sh },
        { x = 0, y = 5000 },
        1,
        4,
        {},
        { x = 0, y = 0 },
        0.25
    )
    confirm(sent == 1 and retreated == 1 and moved == 1)

    -- Catch-22 regression: during HOLD_REBUILD / WAIT_WAVE (execute_wave not called),
    -- retreat_shattered_infantry still releases <25% companies via Retreat_Company and removes them.
    local hold_forces = { infantry = { c_ok, c_sh }, tanks = {}, hq_x = 0, hq_y = 0 }
    local rel_n = AttackAdapter.retreat_shattered_infantry(ctx, hold_forces, 0.25)
    confirm(rel_n == 1 and #hold_forces.infantry == 1 and hold_forces.infantry[1].id == 1)

    -- Live HOLD_REBUILD tick retreats shattered companies without execute_wave running.
    local env, gd, orders = make_late_smoke_env(nil, {
        { id = 9411, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6000 },
    }, false, 3)
    local live_retreats = 0
    env.PGServer.Retreat_Company = function()
        live_retreats = live_retreats + 1
    end
    local inf_list = gd.Assets.OffensiveCompanies
    inf_list[1].hp = 0.15
    inf_list[2].hp = 0.15
    env.OffenseManager:Init(1, gd)
    local slot = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack
    slot.data = {
        phase = 'HOLD_REBUILD',
        hold_ticks = 2,
        called_off = true,
        last_order = 'CALL_OFF_HOLD',
    }
    env.V2_BestAI_DefenseTick()
    confirm(live_retreats == 2 and orders ~= nil)
end

local function assert_hq_abort_and_stall(base_p)
    -- Abort on losses >= 5.0: resets axis_losses to 0 on fallback CP 9302, marks HQ 9309 failed,
    -- and does NOT leak HQ losses onto 9302 to trigger an immediate false CALL_OFF_HOLD.
    base_p.hq_status = nil
    local st_hq_bleed = {
        phase = 'ASSAULT',
        axis_id = 9309,
        axis_x = 0,
        axis_y = 9000,
        axis_kind = 'HQ',
        hq_push_active = true,
        initial_enemy_cps = 3,
        recon_done = true,
        wave_launched = true,
        wave_arrived = true,
        wave_cap = 6,
        axis_losses = 5.5,
    }
    local st_abort_loss = step_attack_n(st_hq_bleed, base_p, 1)
    confirm(st_abort_loss.hq_push_active == false)
    confirm(st_abort_loss.axis_id == 9302)
    confirm(st_abort_loss.axis_losses == 0)
    confirm(st_abort_loss.failed_axis_id == 9309)
    confirm(st_abort_loss.phase ~= 'HOLD_REBUILD')
    -- Next tick on 9302 stays on 9302 without re-diving failed HQ 9309 or calling off.
    local st_abort_next = step_attack_n(st_abort_loss, base_p, 1)
    confirm(st_abort_next.axis_id == 9302)
    confirm(st_abort_next.phase ~= 'HOLD_REBUILD')

    -- Stalled HQ push (phase_ticks >= wave_stall_ticks, mob >= 4, losses < 5.0) replans onto 9302,
    -- clears hq_push_active, marks HQ failed, and does NOT flip back into an infinite HQ stall loop.
    local st_hq_stall = {
        phase = 'CLOSING',
        phase_ticks = AttackData.wave_stall_ticks,
        axis_id = 9309,
        axis_x = 0,
        axis_y = 9000,
        axis_kind = 'HQ',
        hq_push_active = true,
        initial_enemy_cps = 3,
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 6,
        axis_losses = 1.0,
        stalled_waves = 0,
    }
    local st_post_stall = step_attack_n(st_hq_stall, base_p, 1)
    confirm(st_post_stall.hq_push_active == false)
    confirm(st_post_stall.axis_id == 9302)
    confirm(st_post_stall.failed_axis_id == 9309)
    local st_post_stall2 = step_attack_n(st_post_stall, base_p, 1)
    confirm(st_post_stall2.hq_push_active == false)
    confirm(st_post_stall2.axis_id == 9302)
end

local function test_patch05_breakthrough_hq_push()
    local base_p = {
        era = 'mid',
        hq_x = 0,
        hq_y = 0,
        wave_x = 0,
        wave_y = 5000,
        supply = 300,
        ready_infantry = 7,
        ready_tanks = 1,
        attack_losses = 0,
        assets = {},
        enemy_objects = {
            { id = 9301, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = -2000, y = 5000, visible = false },
            { id = 9302, type_name = 'CAPTURE_POINT_ALLIED_02_000', x = 2000, y = 5000, visible = false },
            { id = 9309, type_name = 'TRENCH_HQ_ALLIED', x = 0, y = 9000, visible = false },
        },
    }
    -- Only 1 of 3 CPs captured (2 left): must NOT dive HQ yet.
    local st1 = step_attack_n({ initial_enemy_cps = 3 }, base_p, 1)
    confirm(st1.hq_push_active == false and st1.axis_kind == 'CONTROL_POINT')
    -- 2 of 3 CPs captured (1 left) with 8 mobile & 0 blockers: commits to HQ push with 2-company reserve
    -- (wave_cap == 6, NOT 8) and does NOT spoof empty_handover.
    base_p.enemy_objects = {
        { id = 9302, type_name = 'CAPTURE_POINT_ALLIED_02_000', x = 2000, y = 5000, visible = false },
        { id = 9309, type_name = 'TRENCH_HQ_ALLIED', x = 0, y = 9000, visible = false },
    }
    local st2 = step_attack_n({ initial_enemy_cps = 3 }, base_p, 1)
    confirm(
        st2.hq_push_active == true
            and st2.axis_id == 9309
            and st2.axis_kind == 'HQ'
            and st2.wave_cap == 6
            and st2.empty_handover == false
    )
    -- Abort: when own HQ is threatened during active HQ push, MUST replan off HQ onto remaining CP 9302.
    base_p.hq_status = { hq_threatened = true, hq_garrison = 0, available_reserves = 4 }
    local st_abort = step_attack_n(st2, base_p, 1)
    confirm(
        st_abort.hq_push_active == false and st_abort.axis_id == 9302 and st_abort.axis_kind == 'CONTROL_POINT'
    )
    assert_hq_abort_and_stall(base_p)

    -- Failed HQ axis after HOLD_REBUILD must NOT immediately re-dive HQ.
    base_p.hq_status = nil
    local st_fail = step_attack_n({ initial_enemy_cps = 3, failed_axis_id = 9309 }, base_p, 1)
    confirm(st_fail.hq_push_active == false and st_fail.axis_id == 9302)

    -- select_prep_target 4800u HQ radius: includes MG spur at 4400u from HQ, excludes at 5000u.
    local hq_axis = { id = 9309, kind = 'HQ', x = 0, y = 9000 }
    local near_spur = { id = 9311, kind = 'SPUR_MG', x = 0, y = 4600 }
    local far_spur = { id = 9312, kind = 'SPUR_MG', x = 0, y = 4000 }
    local prep_near = AttackRule.select_prep_target(AttackData, { near_spur, far_spur }, {}, hq_axis)
    confirm(prep_near ~= nil and prep_near.id == 9311)
    local prep_far = AttackRule.select_prep_target(AttackData, { far_spur }, {}, hq_axis)
    confirm(prep_far == nil)

    -- V2_AI_Attack HQ 1800u self-defense & turret/spur skip inside candidate_target_priority:
    -- Infantry on HQ push skips on-axis MG spur/turret AND engages off-axis infantry at 1500u (not 2500u).
    local attacked_ids = {}
    local atk_ctx = {
        game = {
            Get_Object_ID = function(o)
                return o.id
            end,
            Get_Object_Position = function(o)
                return o.x, o.y
            end,
            Get_Object_Type_Name = function(o)
                return o.tn
            end,
            Get_Company_Health = function()
                return 1.0
            end,
            Get_Company_Max_Health = function()
                return 1.0
            end,
        },
        server = {
            Order_Company_With_Target_Object = function(_, _, tgt)
                attacked_ids[#attacked_ids + 1] = tgt.id
                return true
            end,
            Order_Company_With_Target_Position = function()
                return true
            end,
        },
        data = {},
        defense = {
            target_pos = function(_, o)
                return o.x, o.y
            end,
        },
    }
    local inf = { id = 1, x = 0, y = 4000, tn = 'COMPANY_INF_GERMAN_00' }
    local spur_on_axis = {
        ref = { id = 81, tn = 'TRENCH_SPUR_MG_ALLIED' },
        x = 0,
        y = 5500,
        is_tank = false,
        is_turret = true,
    }
    local close_off_inf = {
        ref = { id = 82, tn = 'COMPANY_INF_BRITISH_00' },
        x = 1500,
        y = 4000,
        is_tank = false,
        is_turret = false,
    }
    local far_off_inf = {
        ref = { id = 83, tn = 'COMPANY_INF_BRITISH_00' },
        x = 2500,
        y = 4000,
        is_tank = false,
        is_turret = false,
    }
    AttackAdapter.execute_wave(
        atk_ctx,
        { inf },
        hq_axis,
        1,
        4,
        { spur_on_axis, close_off_inf },
        { x = 0, y = 0 },
        0.25
    )
    confirm(#attacked_ids == 1 and attacked_ids[1] == 82)
    attacked_ids = {}
    AttackAdapter.execute_wave(
        atk_ctx,
        { inf },
        hq_axis,
        1,
        4,
        { spur_on_axis, far_off_inf },
        { x = 0, y = 0 },
        0.25
    )
    confirm(#attacked_ids == 0)

    -- V2/Store reload validation of new Wave 3 persisted fields.
    local rt = make_runtime()
    local saved = Store.start(rt, 0, nil, false)
    saved.slots.enemy_commander_attack.data = {
        phase = 'CLOSING',
        axis_id = 9309,
        axis_kind = 'HQ',
        hq_push_active = true,
        initial_enemy_cps = 3,
        failed_axis_id = 9301,
        flank_pin_axis_id = 9309,
    }
    local hydrated = Store.start(rt, 0, saved, true)
    confirm(hydrated.slots.enemy_commander_attack.disabled ~= true)
    confirm(hydrated.slots.enemy_commander_attack.data.hq_push_active == true)
    confirm(hydrated.slots.enemy_commander_attack.data.initial_enemy_cps == 3)
    confirm(hydrated.slots.enemy_commander_attack.data.failed_axis_id == 9301)
    confirm(hydrated.slots.enemy_commander_attack.data.flank_pin_axis_id == 9309)
    confirm(AttackRule.valid({ hq_push_active = 'yes' }, AttackData, 0, Util) == false)
end

local function test_patch06_flank_pin_barrage()
    -- Pure reducer: flank pin does NOT fire on RECON or FIRE_SUPPORT, DOES fire once on wave motion
    -- when light_ready == true and supply >= 80 with an off-axis CP >= 3500u away.
    local objs = {
        { id = 9401, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = -3000, y = 6000, visible = false },
        { id = 9403, type_name = 'TRENCH_SPUR_MG_00', x = -3000, y = 5800, visible = false },
        { id = 9402, type_name = 'CAPTURE_POINT_ALLIED_02_000', x = 3000, y = 6000, visible = false },
    }
    local p_recon = {
        era = 'mid',
        hq_x = -3000,
        hq_y = 0,
        wave_x = -3000,
        wave_y = 2000,
        supply = 200,
        ready_infantry = 6,
        enemy_objects = objs,
        assets = { light_ready = true, recon_air_ready = true },
    }
    local st_r = step_attack_n({}, p_recon, 1)
    confirm(st_r.last_order == 'RECON' and st_r.flank_pin_target_id == nil)
    -- FIRE_SUPPORT tick must NOT also emit flank pin (zero battery collision with PREP_FIRE).
    objs[2].visible = true
    objs[2].scouted = true
    local st_fs = step_attack_n({
        phase = 'PREP_FIRE',
        axis_id = 9401,
        axis_x = -3000,
        axis_y = 6000,
        axis_kind = 'CONTROL_POINT',
        recon_done = true,
        prep_attempts = 0,
    }, p_recon, 1)
    confirm(st_fs.last_order == 'FIRE_SUPPORT' and st_fs.flank_pin_target_id == nil)
    -- Wave launch tick emits flank pin once on off-axis CP 9402.
    local st_w = step_attack_n({
        phase = 'PREP_FIRE',
        axis_id = 9401,
        axis_x = -3000,
        axis_y = 6000,
        axis_kind = 'CONTROL_POINT',
        recon_done = true,
        prep_attempts = 8,
    }, p_recon, 1)
    confirm(
        st_w.last_order == 'ADVANCE_WAVE'
            and st_w.flank_pin_axis_id == 9401
            and st_w.flank_pin_target_id == 9402
            and st_w.flank_pin_support == 'light_suppress'
    )
    -- Subsequent closing tick on same axis must NOT re-fire flank pin.
    local st_w2 = step_attack_n(st_w, p_recon, 1)
    confirm(st_w2.flank_pin_axis_id == 9401 and st_w2.flank_pin_target_id == nil)

    -- Live tick: dispatches flank pin strictly on bats.light without colliding with FIRE_SUPPORT.
    local env, gd, orders = make_late_smoke_env(nil, {
        { id = 9401, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = -3000, y = 6000 },
        { id = 9402, owner = 2, kind = 'CAPTURE_POINT_ALLIED_02_000', x = 3000, y = 6000 },
    }, false, 6)
    env.OffenseManager:Init(1, gd)
    for _ = 1, 6 do
        env.V2_BestAI_DefenseTick()
    end
    local atk = env.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    confirm(atk.flank_pin_axis_id ~= nil and #orders.fires >= 1)
end

local function test_ground_aware_speed_timing_and_axis()
    -- 1. Effective speed & stall limit scaling across dry, rain, water, dry Rainy Season, and water+rain.
    local spd_dry, m_dry = AttackRule.effective_infantry_speed(AttackData, nil)
    confirm(spd_dry == 200.0 and m_dry == 1.0)
    confirm(AttackRule.effective_stall_limit(AttackData, nil) == 60)
    local spd_rain, m_rain = AttackRule.effective_infantry_speed(AttackData, { rain = true })
    confirm(spd_rain == 150.0 and m_rain == 0.75)
    confirm(AttackRule.effective_stall_limit(AttackData, { rain = true }) == 80)
    -- Dry-ground Rainy Season sets MuddyGroundSlow without Region_Water_00: must NOT double-count!
    local spd_dry_rain, m_dry_rain =
        AttackRule.effective_infantry_speed(AttackData, { wave_slowed = true, rain = true })
    confirm(spd_dry_rain == 150.0 and m_dry_rain == 0.75)
    confirm(AttackRule.effective_stall_limit(AttackData, { wave_slowed = true, rain = true }) == 80)
    local spd_wat, m_wat = AttackRule.effective_infantry_speed(AttackData, { water_frac = 1.0 })
    confirm(spd_wat == 100.0 and m_wat == 0.50)
    confirm(AttackRule.effective_stall_limit(AttackData, { water_frac = 1.0 }) == 120)
    -- Additive stock MaxSpeed stacking: mud (-0.50) + single rain (-0.25) = 0.25x (50 u/s).
    local spd_both, m_both =
        AttackRule.effective_infantry_speed(AttackData, { vanguard_in_water = true, rain = true })
    confirm(spd_both == 50.0 and m_both == 0.25)
    confirm(AttackRule.effective_stall_limit(AttackData, { vanguard_in_water = true, rain = true }) == 120)

    -- 2. Barrage timing holds early fire when wading through water, fires once wading infantry close in.
    local light = AttackData.fire_support.light_suppress
    local trench = { id = 9601, kind = 'FIRING_TRENCH', x = 0, y = 4200 }
    local ok_dry, eta_dry = AttackRule.check_barrage_timing(AttackData, 0, 0, trench, light, nil)
    local ok_wat, eta_wat =
        AttackRule.check_barrage_timing(AttackData, 0, 0, trench, light, { water_frac = 1.0 })
    confirm(ok_dry == true and math.abs(eta_dry - 9.0) < 0.01)
    confirm(ok_wat == false and math.abs(eta_wat - 18.0) < 0.01)
    confirm(AttackRule.check_barrage_timing(AttackData, 0, 900, trench, light, { water_frac = 1.0 }) == true)

    -- 3. Axis selection avoids flooded approaches and favours cover staging pockets.
    local dry_vs_wet = AttackRule.plan_axis(AttackData, {
        { id = 9611, kind = 'CONTROL_POINT', x = -1500, y = 5000, approach_water_frac = 0.8 },
        { id = 9612, kind = 'CONTROL_POINT', x = 1500, y = 5500, approach_water_frac = 0.0 },
    }, 0, 0)
    confirm(dry_vs_wet ~= nil and dry_vs_wet.id == 9612)
    local cover_vs_bare = AttackRule.plan_axis(AttackData, {
        { id = 9613, kind = 'CONTROL_POINT', x = -1500, y = 5000, approach_cover_frac = 0.0 },
        { id = 9614, kind = 'CONTROL_POINT', x = 1500, y = 5200, approach_cover_frac = 0.6 },
    }, 0, 0)
    confirm(cover_vs_bare ~= nil and cover_vs_bare.id == 9614)
end

local function score_by_option_id(list, id)
    for i = 1, #list do
        if list[i].spec.id == id then
            return list[i].score
        end
    end
    return 0
end

local function test_ground_aware_cover_and_adapter()
    -- 4. Cover fire support down-weights heavy HE, keeps airburst unpenalized, boosts gas/suppression.
    local bare_inf = { id = 9621, kind = 'COMPANY', x = 0, y = 4000 }
    local cov_inf = { id = 9622, kind = 'COMPANY', x = 0, y = 4000, in_cover = true }
    local assets = { light_ready = true, heavy_ready = true, gas_ready = true, airburst_ready = true }
    local sc_bare = AttackRule.score_fire_options(AttackData, bare_inf, AttackData.eras.late, 500, assets)
    local sc_cov = AttackRule.score_fire_options(AttackData, cov_inf, AttackData.eras.late, 500, assets)
    confirm(score_by_option_id(sc_cov, 'heavy_area') < score_by_option_id(sc_bare, 'heavy_area'))
    confirm(score_by_option_id(sc_cov, 'airburst') == score_by_option_id(sc_bare, 'airburst'))
    confirm(score_by_option_id(sc_cov, 'light_suppress') > score_by_option_id(sc_bare, 'light_suppress'))
    confirm(score_by_option_id(sc_cov, 'gas') > score_by_option_id(sc_bare, 'gas'))

    -- 5. Adapter signed-32-bit region discovery, dry Rainy Season guard, and EnvironmentPlayer Winter freeze.
    local env_winter, ai_winter = false, false
    local env_player = { id = 99 }
    local mock_game = {
        Get_Environment_Player = function()
            return env_player
        end,
        Is_Object_Valid = function(o)
            return o ~= nil
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Object_Position = function(o)
            return o.x, o.y
        end,
        Get_Terrain_Region_Name = function(bit)
            if bit == 31 then
                return 'Region_Water_00'
            end
            if bit == 10 then
                return 'Region_Cover_00'
            end
            return nil
        end,
        Get_Terrain_Region_Bits_At_Location = function(x, _)
            if x < 0 then
                return -2147483648 -- signed 32-bit bit 31 = Region_Water_00
            end
            return 1024 -- bit 10 = Region_Cover_00
        end,
        Is_Object_In_State = function(o, st)
            if o == 1 and st == 'TacticalMovementSpeedDecrease' then
                return true
            end
            if o == 1 and st == 'StrategicWeatherSeasonWinter' then
                return ai_winter
            end
            if o == env_player and st == 'StrategicWeatherSeasonWinter' then
                return env_winter
            end
            return type(o) == 'table' and o.mud == true and st == 'MuddyGroundSlow'
        end,
    }
    local bits = AttackAdapter.discover_ground_bits(mock_game)
    confirm(bits.water == 31 and bits.cover == 10)
    local wf, cf = AttackAdapter.sample_segment_ground(mock_game, bits, -2000, 0, -2000, 6000)
    confirm(wf == 1.0 and cf == 0.0)
    local wf2, cf2 = AttackAdapter.sample_segment_ground(mock_game, bits, 2000, 0, 2000, 6000)
    confirm(wf2 == 0.0 and cf2 == 1.0)
    local function query_mock_ground(x)
        return AttackAdapter.collect_ground_context(
            mock_game,
            { AIPlayer = 1 },
            { infantry = { { id = 2, x = x, y = 1000, mud = true } }, tanks = {}, hq_x = x, hq_y = 0 },
            { x = x, y = 6000 },
            bits,
            Defense,
            x,
            1000
        )
    end
    -- Dry-ground Rainy Season: vanguard at x=2000 (not in Region_Water_00) has MuddyGroundSlow from rain.
    local gctx_dry_rain = query_mock_ground(2000)
    confirm(gctx_dry_rain ~= nil and gctx_dry_rain.rain == true)
    confirm(gctx_dry_rain.wave_slowed == nil and gctx_dry_rain.vanguard_in_water == nil)
    -- Vanguard actually standing in Region_Water_00 during Rainy Season sets vanguard_in_water + water_frac.
    local gctx_wet = query_mock_ground(-2000)
    confirm(gctx_wet ~= nil and gctx_wet.vanguard_in_water == true and gctx_wet.water_frac == 1.0)
    -- Stock/0.22 Winter: AIPlayer winter state does NOT freeze Region_Water_00 (EnvironmentPlayer owns aura).
    ai_winter = true
    local gctx_ai_win = query_mock_ground(-2000)
    confirm(gctx_ai_win ~= nil and gctx_ai_win.water_frac == 1.0)
    -- When EnvironmentPlayer carries StrategicWeatherSeasonWinter, water zeroes while cover stays intact.
    env_winter = true
    local works = {
        { id = 1, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = -2000, y = 6000 },
        { id = 2, type_name = 'CAPTURE_POINT_ALLIED_02_000', x = 2000, y = 6000 },
    }
    AttackAdapter.annotate_work_ground(mock_game, bits, works, 2000, 0, AttackRule)
    confirm(works[1].approach_water_frac == nil and works[2].approach_cover_frac == 1.0)
    local gctx_frz = query_mock_ground(-2000)
    confirm(gctx_frz ~= nil and gctx_frz.water_frac == nil and gctx_frz.vanguard_in_water == nil)

    -- 6. Flooded/rainy approach does NOT falsely stall at tick 60 (scales stall budget to 120 ticks).
    local st_wade = step_attack_n({
        phase = 'CLOSING',
        phase_ticks = 65,
        axis_id = 9631,
        axis_x = 0,
        axis_y = 6000,
        axis_kind = 'CONTROL_POINT',
        recon_done = true,
        wave_launched = true,
        wave_arrived = false,
        wave_cap = 6,
        stalled_waves = 1,
    }, {
        era = 'mid',
        hq_x = 0,
        hq_y = 0,
        wave_x = 0,
        wave_y = 2500,
        supply = 300,
        ready_infantry = 6,
        attack_losses = 0,
        ground = { water_frac = 1.0, rain = true },
        enemy_objects = {
            { id = 9631, type_name = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 6000, visible = false },
        },
        assets = {},
    }, 1)
    confirm(st_wade.phase == 'CLOSING' and st_wade.called_off == false and st_wade.stalled_waves == 1)
end

local function make_painted_ground_live_env(enemies, inf_count)
    local lenv, lgd, lcalls, lrefs, lreceipts = make_late_smoke_env(nil, enemies, false, inf_count)
    local orig_in_state = lenv.PGGame.Is_Object_In_State
    lenv.PGGame.Get_Terrain_Region_Name = function(bit)
        if bit == 31 then
            return 'Region_Water_00'
        end
        if bit == 10 then
            return 'Region_Cover_00'
        end
        return nil
    end
    lenv.PGGame.Get_Terrain_Region_Bits_At_Location = function(x, _)
        if x < 0 then
            return -2147483648 + 1024 -- both Region_Water_00 and Region_Cover_00 painted
        end
        return 1024 -- dry Region_Cover_00 only
    end
    lenv.PGGame.Is_Object_In_State = function(o, st)
        if st == 'InCoverRegion' and type(o) == 'table' and o.owner == 2 then
            return true
        end
        if st == 'TacticalMovementSpeedDecrease' and o == lgd.AIPlayer then
            return true
        end
        if st == 'MuddyGroundSlow' and type(o) == 'table' and o.owner == 1 then
            return true
        end
        return orig_in_state(o, st)
    end
    return lenv, lgd, lcalls, lrefs, lreceipts
end

local function make_painted_120_enemies()
    local enemies = {
        { id = 9701, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = -2500, y = 5000 },
        { id = 9702, owner = 2, kind = 'CAPTURE_POINT_ALLIED_02_000', x = 2500, y = 5300 },
        { id = 9703, owner = 2, kind = 'COMPANY_TANK_BRITISH_MKIV_00', x = 2500, y = 5100 },
    }
    for i = 1, 118 do
        local side_x = (i % 2 == 0) and -2500 or 2500
        enemies[#enemies + 1] = {
            id = 9710 + i,
            owner = 2,
            kind = (math.floor(i / 2) % 2 == 0) and 'FIRING_TRENCH_ALLIED' or 'TRENCH_SPUR_MG_ALLIED',
            x = side_x + (i % 10) * 80,
            y = 4800 + math.floor((i % 59) / 10) * 60,
        }
    end
    for i = 1, 29 do
        enemies[#enemies + 1] = {
            id = 9850 + i,
            owner = 2,
            kind = 'COMPANY_INF_BRITISH_00',
            x = 2200 + i * 20,
            y = 5000,
        }
    end
    return enemies
end

local function find_snapshot_entry(list, id)
    for i = 1, #list do
        if list[i].id == id then
            return list[i]
        end
    end
    return nil
end

local function test_ground_aware_live_painted_budget_and_tank_cover()
    -- 7. Live V2_BestAI_DefenseTick on a dense dual-painted map (120 enemy works + 30 covered companies
    -- incl. tanks + dry Rainy Season): stays under util.copy 2048 cap, avoids flooded CP, excludes tanks
    -- from in_cover, and never double-counts dry-ground MuddyGroundSlow.
    local lenv, lgd, _, _, lreceipts = make_painted_ground_live_env(make_painted_120_enemies(), 12)
    lgd.ObjectsToTrack.COMPANY_TANK_BRITISH_MKIV_00 = 'TANK'
    local live_w, live_emitted = make_stage2_witness(lenv)
    ---@type table?
    local seen_payload = nil
    lenv.V2_BestAI_AttachWitness({
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_attack = true,
        on_attack_decision = function(payload, st, exec, ticks, srv)
            seen_payload = payload
            live_w.on_attack_decision(payload, st, exec, ticks, srv)
        end,
        on_attack_fallback = function()
            lreceipts[#lreceipts + 1] = 'AI.V2_TEST2_atk_fallback'
        end,
    })
    lenv.OffenseManager:Init(1, lgd)
    for _ = 1, 6 do
        lenv.V2_BestAI_DefenseTick()
    end
    local atk_slot = lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack
    confirm(atk_slot ~= nil and atk_slot.disabled ~= true)
    confirm(not has_receipt(lreceipts, 'AI.V2_TEST2_atk_fallback'))
    confirm(live_emitted['AI.V2_TEST2_atk_cpy_90'] == nil)
    confirm(atk_slot.data.axis_id == 9702)
    if not seen_payload then
        error('expected seen_payload')
    end
    local g = seen_payload.ground
    confirm(type(g) == 'table' and g.rain == true and g.vanguard_in_water == nil)
    local tank_entry = find_snapshot_entry(seen_payload.enemy_objects, 9703)
    local inf_entry = find_snapshot_entry(seen_payload.enemy_objects, 9851)
    confirm(tank_entry ~= nil and tank_entry.in_cover == nil)
    confirm(inf_entry ~= nil and inf_entry.in_cover == true)
end

local function test_ground_aware_live_stall_reset_and_scramble_retreat()
    -- 8. Live V2_BestAI_DefenseTick: (a) stall tick clears stale scouted/suppressed flags on enemies
    -- before core.dispatch so replanned axis does not skip recon; (b) shattered infantry (<25% HP)
    -- retreats via Retreat_Company BEFORE SCRAMBLE_HQ dispatches healthy infantry to HQ trench.
    local lenv, lgd = make_late_smoke_env(nil, {
        { id = 9911, owner = 2, kind = 'CAPTURE_POINT_ALLIED_01_000', x = 0, y = 5000 },
        { id = 9912, owner = 2, kind = 'CAPTURE_POINT_ALLIED_02_000', x = 3500, y = 5200 },
    }, false, 6)
    ---@type table[]?
    local seen_stall_enemies = nil
    lenv.V2_BestAI_AttachWitness({
        forced_persona = 'ELASTIC_COUNTERPUNCHER',
        force_attack = true,
        on_attack_decision = function(payload)
            seen_stall_enemies = payload.enemy_objects
        end,
    })
    lenv.OffenseManager:Init(1, lgd)
    lenv.V2_BestAI_DefenseTick()
    local atk = lenv.V2_BestAI_StoreRoot().slots.enemy_commander_attack.data
    atk.wave_launched = true
    atk.phase = 'CLOSING'
    atk.phase_ticks = AttackData.wave_stall_ticks
    lenv.V2_BestAI_State.scouted_ids = { [9911] = true, [9912] = true }
    lenv.V2_BestAI_State.suppressed_ids = { [9911] = true, [9912] = true }
    lenv.V2_BestAI_DefenseTick()
    if not seen_stall_enemies then
        error('expected seen_stall_enemies')
    end
    for i = 1, #seen_stall_enemies do
        confirm(seen_stall_enemies[i].scouted == nil and seen_stall_enemies[i].suppressed == nil)
    end

    -- (b) Reordered retreat_shattered_infantry -> execute_rebalance under SCRAMBLE_HQ.
    local retreated, garrisoned = {}, {}
    lenv.PGServer.Retreat_Company = function(co)
        retreated[co.id] = true
        return true
    end
    lenv.PGServer.Order_Company_Garrison_Trench = function(co, tr)
        garrisoned[co.id] = tr and tr.id or true
        return true
    end
    lenv.PGGame.Get_Company_Health = function(co)
        return co.hp or 400
    end
    lenv.PGGame.Get_Company_Max_Health = function()
        return 400
    end
    local hq_trench = { id = 9980, owner = 1, kind = 'FIRING_TRENCH_GERMAN', x = 0, y = 100 }
    local healthy = { id = 9981, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 500, y = 2500, hp = 400 }
    local shattered = { id = 9982, owner = 1, kind = 'COMPANY_INF_GERMAN_00', x = 500, y = 2600, hp = 50 }
    local enemy_at_hq = { id = 9983, owner = 2, kind = 'COMPANY_INF_ALLIED_00', x = 0, y = 400 }
    lgd.MyHQTrench = hq_trench
    lgd.Assets.DefensiveCompanies = { healthy, shattered }
    lgd.Assets.OffensiveCompanies = { healthy, shattered }
    lgd.SpottedEnemyCompanies = { [enemy_at_hq] = true }
    lenv.V2_BestAI_DefenseTick()
    confirm(retreated[9982] == true and retreated[9981] == nil)
    confirm(garrisoned[9981] == 9980 and garrisoned[9982] == nil)
end

test_patch04_failed_axis_memory_and_fort_penalty()
test_patch03_picket_call_off()
test_patch02_shattered_infantry_release()
test_patch05_breakthrough_hq_push()
test_patch06_flank_pin_barrage()
test_ground_aware_speed_timing_and_axis()
test_ground_aware_cover_and_adapter()
test_ground_aware_live_painted_budget_and_tank_cover()
test_ground_aware_live_stall_reset_and_scramble_retreat()
print('test_enemy_commander_stage2: PASS')
