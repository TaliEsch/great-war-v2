-- Stage 6a + 6b Strategic Enemy Commander offline test suite (gq-ai-desk-3 Arm C + gq-ai-desk-4 Arm N).
-- Verifies pure strategic rules, game adapter, all 4 Arm C safety rails, all 3 Arm N building rails,
-- zero Misc.GetDifficulty reads, zero-upvalue SaveLoad-safe callbacks, loaded-save migration, and
-- refused support-move into occupied region witness detection.

local fixture, confirm = dofile('tools/lua/harness.lua')
local root_lua = (arg[1] and arg[1] ~= '') and arg[1] or 'mod/Data/luaversions/current/lua/'
local load_mod, make_env = fixture((arg[2] or ''):match('.+'))

local function load_pure(rel_path)
    return load_mod(root_lua .. rel_path, make_env())
end

local StratData = load_pure('V2/Mechanics/enemy_commander_strategicData.lua')
local StratRule = load_pure('V2/Mechanics/enemy_commander_strategic.lua')
local StratAdapter = load_pure('AI/V2_Strategies/V2_AI_Strategic.lua')

local function test_pure_cashflow_and_dynamic_limits()
    confirm(StratRule.valid({}, StratData) == true)
    local next_st, intents = StratRule.step({ ok = true })
    confirm(next_st.ok == true and #intents == 0)
    confirm(StratRule.parse_structure_level('STRATEGIC_STRUCTURE_SUPPLY_DEPOT_02') == 2)
    confirm(StratRule.parse_structure_level('STRATEGIC_STRUCTURE_HOSPITAL_03') == 3)
    confirm(StratRule.parse_structure_level(nil) == 1)

    -- Turn 1 cashflow without prior end gold initializes at gross income and 0 drain.
    local cf1 = StratRule.compute_cashflow(1600, 2400, nil, nil, nil, 500, StratData)
    confirm(cf1.reserve_inf == 500 and cf1.reserve_major == 800 and cf1.econ_health == 1.0)

    -- Turn 2 under -1200g/t external drain: net inflow = 400, drain = 1200 -> reserve_major rises, health drops.
    local cf2 = StratRule.compute_cashflow(1600, 1400, 1000, cf1.ema_net, cf1.ema_drain, 500, StratData)
    confirm(cf2.econ_health < cf1.econ_health and cf2.econ_health >= StratData.econ_health_min)
    confirm(cf2.ema_drain > 700)

    -- Sustained severe drain raises major floor above 0.5*gross.
    local cf3 = StratRule.compute_cashflow(1600, 1000, 1000, cf2.ema_net, cf2.ema_drain, 500, StratData)
    confirm(cf3.reserve_major >= 1000)

    -- Safety rails: max_atk <= 12 and min_def in [1, 2] even on extreme army sizes.
    local costs = { inf = 100, tank = 800, arty = 900, air = 600 }
    local ratios = { def_ratio = 0.5, pri_mult = 2.5, min_attack_corps = 4 }
    local lim_big = StratRule.compute_dynamic_limits({
        inf_total = 120,
        front_count = 6,
        empty_fronts = 0,
        max_enemy_front = 10,
        sum_enemy_front = 48,
        front_def_need = 24,
    }, { balance = 4000, assault_min = 500, desired_min = 1500 }, costs, ratios, 1.0, StratData)
    confirm(lim_big.max_atk == 12)
    confirm(lim_big.min_def == 2)
    confirm(lim_big.wait_turns == 0)
    confirm(lim_big.max_tanks > 0 and lim_big.max_arty > 0 and lim_big.max_air > 0)

    -- Infantry deficit rail: zeroes luxury support builds while prioritizing infantry queue.
    local lim_def = StratRule.compute_dynamic_limits({
        inf_total = 8,
        front_count = 10,
        empty_fronts = 3,
        max_enemy_front = 4,
        sum_enemy_front = 20,
        front_def_need = 14,
    }, { balance = 600, assault_min = 500, desired_min = 1500 }, costs, ratios, 0.5, StratData)
    confirm(lim_def.min_def == 1)
    confirm(lim_def.max_tanks == 0 and lim_def.max_arty == 0 and lim_def.max_air == 0)
    confirm(lim_def.inf_build_count >= 2 and lim_def.wait_turns == 1)
end

local function test_pure_support_targets_and_building_roi()
    -- Degenerate 1-active-front layout: 10 aircraft total, only region 19 has weight > 0.
    -- Rail = 3 caps region 19 at 3; rail = 0 (ablation) would allow all 10.
    local regions = {
        { Region = 19, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 3 },
        { Region = 20, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 7 },
    }
    local threat = { [19] = 5, [20] = 0 }
    local planned = { [19] = true }
    local capped = StratRule.compute_support_targets(regions, threat, planned, 2.5, 0.5, 3)
    confirm(capped.air[19] == 3)
    local m_cap, reason = StratRule.can_move_support(regions[2], regions[1], capped.air, planned, 7, 3, 7)
    confirm(m_cap == 0 and reason == 'dest at dynamic cap')

    local uncapped = StratRule.compute_support_targets(regions, threat, planned, 2.5, 0.5, 0)
    confirm(uncapped.air[19] == 10)
    local m_open = StratRule.can_move_support(regions[2], regions[1], uncapped.air, planned, 7, 3, 7)
    confirm(m_open == 1)

    -- Combat heat decay & updates.
    local h1 = StratRule.update_combat_heat({}, {
        { RegionID = 19, AIOwned = true, Fatigue = 1, AttackedThisTurn = true, CurStars = 2, MaxStars = 4 },
        { RegionID = 20, AIOwned = false, Fatigue = 0, AttackedThisTurn = false, CurStars = 3, MaxStars = 3 },
    }, StratData)
    confirm(h1[19] > 2.0 and h1[20] == 0)

    -- Building ROI scorer rejects surrounded/rear hexes, tankless Garages,
    -- airless Airfields, unfatigued Canteens, and early-war SafeHouses.
    local base_ctx = {
        surrounded = false,
        frontline = true,
        my_inf = 4,
        my_tanks = 0,
        my_arty = 0,
        my_air = 0,
        total_corps = 4,
        planned_target_corps = 3,
        is_planned_atk = true,
        enemy_max_inf = 3,
        enemy_air = 0,
        fatigue = 0,
        heat = 1.0,
        stars_lost = 1,
        sup_bank = 2000,
        game_round = 18,
        conn_cnt = 6,
        existing_count = 0,
        depot_lvl = 0,
        cur_lvl = 0,
        next_lvl = 1,
        cost = 400,
        category = 'SupplyDepot',
    }
    local sc_dep, ess = StratRule.score_building_candidate(base_ctx, StratData)
    confirm(sc_dep > 0 and ess == true)

    base_ctx.category = 'Hospital'
    base_ctx.cost = 500
    local sc_hosp = StratRule.score_building_candidate(base_ctx, StratData)
    confirm(sc_hosp > 0)

    for _, skipped in ipairs({ 'Garage', 'Airfield', 'Canteen', 'SafeHouse' }) do
        base_ctx.category = skipped
        local sc = StratRule.score_building_candidate(base_ctx, StratData)
        confirm(sc <= 0, 'expected skip for ' .. skipped)
    end

    -- Late-war SafeHouse with existing infrastructure scores positive; surrounded hex always rejected.
    base_ctx.category = 'SafeHouse'
    base_ctx.game_round = 32
    base_ctx.existing_count = 3
    base_ctx.depot_lvl = 2
    base_ctx.cost = 200
    confirm(StratRule.score_building_candidate(base_ctx, StratData) > 0)
    base_ctx.surrounded = true
    confirm(StratRule.score_building_candidate(base_ctx, StratData) < 0)
end

local function make_strat_env(opts)
    local o = opts or {}
    local env = make_env()
    local state = {
        gold = o.gold or 2500,
        supply = o.supply or 1600,
        built = {},
        espionage_calls = 0,
        conversions = 0,
        move_exec_calls = 0,
        corps_counts = o.corps_counts or {
            [19] = { Infantry = 5, Tank = 1, Artillery = 1, Aircraft = 1 },
            [20] = { Infantry = 4, Tank = 0, Artillery = 0, Aircraft = 2 },
        },
        cpp_allow_stack = o.cpp_allow_stack ~= false,
        structures = o.structures or { [19] = {}, [20] = {} },
        buildable_structures = o.buildable_structures or {},
    }

    -- Runtime trap: Misc.GetDifficulty must NEVER be invoked by Stage 6a+6b code.
    env.Misc = {
        GetDifficulty = function()
            error('Misc.GetDifficulty must not be called by Stage 6a+6b')
        end,
    }

    env.PGGame = {
        Get_Object_Attribute_Value = function(_, attr)
            if attr == 'StrategicResourcesPerTurn' then
                return 1000
            end
            return 0
        end,
        Char_Ptr_To_LuaString = function(s)
            return tostring(s)
        end,
    }

    env.PGAI = {
        AIUtilStrategic_Get_Buildable_Object_List_Count = function()
            return 1
        end,
        AIUtilStrategic_Get_Buildable_Object_List = function(cat)
            local costs = { Infantry = 100, Tank = 800, Artillery = 900, Aircraft = 600 }
            return { [0] = { BuildCost = costs[cat] or 100 } }
        end,
        AIUtilStrategic_Get_Region_Corps_Type_Count = function(rid, cat)
            local row = state.corps_counts[rid]
            return row and row[cat] or 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List_Count = function(rid)
            local list = state.buildable_structures[rid]
            return list and #list or 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List = function(rid)
            local list = state.buildable_structures[rid] or {}
            local zero = {}
            for i = 1, #list do
                zero[i - 1] = list[i]
            end
            return zero
        end,
        AIUtilStrategic_Get_Region_Structures_Count = function(rid)
            local list = state.structures[rid]
            return list and #list or 0
        end,
        AIUtilStrategic_Get_Region_Structures = function(rid)
            local list = state.structures[rid] or {}
            local zero = {}
            for i = 1, #list do
                zero[i - 1] = list[i]
            end
            return zero
        end,
        AIUtilStrategic_Get_Strategic_Resource_To_Supply_Conversion_Rate = function()
            return 1.0
        end,
        AIUtilStrategic_Convert_Resources_To_Supply = function(amt)
            state.gold = state.gold - amt
            state.supply = state.supply + amt
            state.conversions = state.conversions + 1
        end,
        AIUtilStrategic_Build_Object = function(name, rid)
            local cost = (o.build_costs and o.build_costs[name]) or 100
            if state.gold < cost then
                return false
            end
            state.gold = state.gold - cost
            state.built[#state.built + 1] = { name = name, region = rid, cost = cost }
            return true
        end,
    }

    local heatmap = {
        [0] = {
            RegionID = 19,
            AIOwned = true,
            FrontLine = true,
            Surrounded = false,
            Fatigue = 1,
            CurStars = 2,
            MaxStars = 4,
            Corps = 6,
        },
        [1] = {
            RegionID = 20,
            AIOwned = true,
            FrontLine = true,
            Surrounded = false,
            Fatigue = 0,
            CurStars = 3,
            MaxStars = 3,
            Corps = 4,
        },
        [2] = {
            RegionID = 14,
            AIOwned = false,
            FrontLine = true,
            Surrounded = false,
            Fatigue = 0,
            CurStars = 3,
            MaxStars = 3,
            Corps = 3,
        },
    }
    env.TGWStrategicAI = {
        AIPlayer = 1,
        TotalOwnedRegions = 40,
        StrategicGoldBalance = state.gold,
        StrategicSupplyBalance = state.supply,
        StrategicGoldToSupplyConversionAmount = 500,
        Supply_PlannedAssaultMinimum = 500,
        Supply_DesiredMinimumBalance = 1500,
        Supply_DesiredMaximumBalance = 3000,
        Gold_ConvertAbundantSupplyTotal = 5000,
        Defense_CorpsVersusEnemyRatio = 0.5,
        AttackPlanning_PrimaryAssaultScoreTarget = 2.5,
        Behavior_MinimumAttackCorps = 4,
        TYPE_INFANTRY = 'Infantry',
        TYPE_TANK = 'Tank',
        TYPE_ARTILLERY = 'Artillery',
        TYPE_AIRCRAFT = 'Aircraft',
        MOVEMENT_TYPE_AIRCRAFT = 4,
        MOVEMENT_TYPE_ARTILLERY = 3,
        MOVEMENT_TYPE_TANKS = 2,
        MOVEMENT_TYPE_INFANTRY = 1,
        GameRound = o.game_round or 18,
        HeatMap = heatmap,
        HeatMapSize = 3,
        RegionInfantry = { [19] = 5, [20] = 4, [14] = 3 },
        RegionTanks = { [19] = 1, [20] = 0, [14] = 0 },
        RegionArtillery = { [19] = 1, [20] = 0, [14] = 0 },
        RegionAircraft = { [19] = 1, [20] = 2, [14] = 0 },
        RegionConnections = { [19] = { 14, 20 }, [20] = { 19 }, [14] = { 19 } },
        OwnedRegions = {
            {
                Region = 19,
                FrontLine = true,
                Surrounded = false,
                Tanks = 1,
                Artillery = 1,
                Aircraft = 1,
                MovableAircraft = 0,
            },
            {
                Region = 20,
                FrontLine = true,
                Surrounded = false,
                Tanks = 0,
                Artillery = 0,
                Aircraft = 2,
                MovableAircraft = 2,
            },
        },
        AssaultsPlanned = { { AttackingRegion = 19, DefendingRegion = 14 } },
        CorpsShoppingList = {},
        CorpsShoppingListPrices = {},
        MovementOrders = {},
        Get_Region_Fronts = function(_, rid)
            return rid == 19 and { 14 } or {}
        end,
        GetHeatMapIndexFromRegionID = function(_, rid)
            for i = 0, 2 do
                if heatmap[i].RegionID == rid then
                    return i
                end
            end
            return nil
        end,
        UpdateCurrency = function(self)
            self.StrategicGoldBalance = state.gold
            self.StrategicSupplyBalance = state.supply
        end,
        BuildCorpsShoppingList = function() end,
        OnAIClearedToStart = function() end,
        EndTurn = function() end,
        PlanAttacks = function() end,
        ConductEspionage = function()
            state.espionage_calls = state.espionage_calls + 1
        end,
        CanMoveCorps = function()
            return 1
        end,
        ConductMovement = function(self)
            state.move_exec_calls = state.move_exec_calls + 1
            self.MovementOrders = {}
            local m = self:CanMoveCorps(self.OwnedRegions, 2, 1, self.MOVEMENT_TYPE_AIRCRAFT, 0)
            if m and m > 0 then
                self.MovementOrders[1] = { From = 20, To = 19, Type = self.TYPE_AIRCRAFT }
                if state.cpp_allow_stack then
                    state.corps_counts[20].Aircraft = state.corps_counts[20].Aircraft - 1
                    state.corps_counts[19].Aircraft = state.corps_counts[19].Aircraft + 1
                end
            end
        end,
    }
    env.InitializeAI = function() end
    env.UpdateAI = function() end
    env.require = function(name)
        if name == 'AI.TGWStrategicAI' then
            return true
        end
        if name == 'V2.Mechanics.enemy_commander_strategicData' then
            return StratData
        end
        if name == 'V2.Mechanics.enemy_commander_strategic' then
            return StratRule
        end
        if name == 'AI.V2_Strategies.V2_AI_Strategic' then
            return StratAdapter
        end
        return load_mod(root_lua .. string.gsub(name, '%.', '/') .. '.lua', env)
    end
    load_mod(root_lua .. 'AI/V2_BestAI_Strategic.lua', env)
    return env, state
end

local function test_wrapper_cash_floor_all_four_sinks_and_saveload()
    local env, state = make_strat_env({
        gold = 1900,
        supply = 400,
        build_costs = {
            CORPS_SIEGE = 900,
            CORPS_INF = 100,
            STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01 = 400,
            STRATEGIC_STRUCTURE_HOSPITAL_01 = 500,
            STRATEGIC_STRUCTURE_GARAGE_01 = 400,
            STRATEGIC_STRUCTURE_AIR_FIELD_01 = 400,
            STRATEGIC_STRUCTURE_CANTEEN_01 = 300,
            STRATEGIC_STRUCTURE_SAFE_HOUSE_01 = 300,
        },
        buildable_structures = {
            [19] = {
                { Name = 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01', Category = 'SupplyDepot', BuildCost = 400 },
                { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_01', Category = 'Hospital', BuildCost = 500 },
                { Name = 'STRATEGIC_STRUCTURE_GARAGE_01', Category = 'Garage', BuildCost = 400 },
                { Name = 'STRATEGIC_STRUCTURE_CANTEEN_01', Category = 'Canteen', BuildCost = 300 },
                { Name = 'STRATEGIC_STRUCTURE_SAFE_HOUSE_01', Category = 'SafeHouse', BuildCost = 300 },
            },
            [20] = {
                { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_01', Category = 'Hospital', BuildCost = 500 },
            },
        },
    })
    env.InitializeAI(1, 'CENTRAL_POWERS')
    local ai = env.TGWStrategicAI
    -- Gross income = 1000 + 14*40 = 1560 -> reserve_inf = 500, reserve_major = 780.
    confirm(ai._v2_c_reserve_inf == 500 and ai._v2_c_reserve_major == 780)
    confirm(ai.Behavior_MaximumAttackCorps <= 12)
    confirm(ai.Behavior_MinimumDefenseCorps >= 1 and ai.Behavior_MinimumDefenseCorps <= 2)

    -- Zero upvalues on EVERY callback bound on TGWStrategicAI (SaveLoad safety).
    local bound = {
        'ConductEspionage',
        'OnAIClearedToStart',
        'EndTurn',
        'ConvertCurrencyToSupply',
        'Purchase',
        'PurchaseUnits',
        'PlanAttacks',
        'ConductMovement',
        'CanMoveCorps',
        'BuildStructures',
    }
    for i = 1, #bound do
        local fn = ai[bound[i]]
        confirm(type(fn) == 'function')
        if type(debug) == 'table' and type(debug.getinfo) == 'function' then
            local info = debug.getinfo(fn, 'u')
            confirm(info and info.nups == 0, 'non-zero upvalues on ' .. bound[i])
        end
    end

    -- Sink 1 (PurchaseUnits): at 1500g, 900g siege skipped (1500-900=600 < 780), both 100g inf bought -> 1300g.
    state.gold = 1500
    ai.CorpsShoppingList = { 'CORPS_SIEGE', 'CORPS_INF', 'CORPS_INF' }
    ai.CorpsShoppingListPrices = { 900, 100, 100 }
    ai:PurchaseUnits()
    confirm(state.gold == 1300 and #state.built == 2)
    confirm(state.built[1].name == 'CORPS_INF' and state.built[2].name == 'CORPS_INF')

    -- Sink 2 (ConductEspionage): blocked below reserve_major (780), allowed at >= 780.
    state.gold = 700
    ai:ConductEspionage()
    confirm(state.espionage_calls == 0)
    state.gold = 900
    ai:ConductEspionage()
    confirm(state.espionage_calls == 1)

    -- Sink 3 (ConvertCurrencyToSupply): at low supply (400 < 1000) allows down to reserve_inf (500), never below.
    state.gold = 1100
    state.supply = 400
    ai:ConvertCurrencyToSupply()
    confirm(state.conversions == 1 and state.gold == 600 and state.supply == 900)

    -- Sink 4 (BuildStructures): cap <= 2, builds Depot I + Hospital, skips early SafeHouse, respects cash floor.
    state.gold = 2200
    state.supply = 2000
    state.built = {}
    local built_witness = {}
    env.V2_BestAI_Strat_AttachWitness({
        on_structure_built = function(cand)
            built_witness[#built_witness + 1] = cand.Category
        end,
    })
    ai:BuildStructures()
    confirm(#state.built >= 1 and #state.built <= 2)
    confirm(state.built[1].name == 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01')
    confirm(#built_witness == #state.built)
    for i = 1, #state.built do
        confirm(state.built[i].name ~= 'STRATEGIC_STRUCTURE_SAFE_HOUSE_01')
    end
end

local function test_support_stack_refusal_and_loaded_save_migration()
    -- Case A: C++ accepts moving a 2nd Aircraft corps onto occupied region 19 -> witness reports accepted=true.
    local env_ok = make_strat_env({ cpp_allow_stack = true })
    env_ok.InitializeAI(1, 'CENTRAL_POWERS')
    local events_ok = {}
    env_ok.V2_BestAI_Strat_AttachWitness({
        on_support_stack_check = function(ev)
            events_ok[#events_ok + 1] = ev
        end,
    })
    env_ok.TGWStrategicAI:ConductMovement()
    confirm(
        #events_ok == 1
            and events_ok[1].accepted == true
            and events_ok[1].before == 1
            and events_ok[1].after == 2
    )
    confirm(env_ok.TGWStrategicAI._v2_s_cpp_refused_stack ~= true)

    -- Case B: C++ refuses moving a 2nd Aircraft corps onto occupied region 19 -> witness reports accepted=false
    -- and sets _v2_s_cpp_refused_stack = true so future turns auto-clamp per-hex support rail to 1.
    local env_ref = make_strat_env({ cpp_allow_stack = false })
    env_ref.InitializeAI(1, 'CENTRAL_POWERS')
    local events_ref = {}
    env_ref.V2_BestAI_Strat_AttachWitness({
        on_support_stack_check = function(ev)
            events_ref[#events_ref + 1] = ev
        end,
    })
    env_ref.TGWStrategicAI:ConductMovement()
    confirm(
        #events_ref == 1
            and events_ref[1].accepted == false
            and events_ref[1].before == 1
            and events_ref[1].after == 1
    )
    confirm(env_ref.TGWStrategicAI._v2_s_cpp_refused_stack == true)
    -- Next movement pass automatically enforces rail = 1, so CanMoveCorps returns 0 for occupied region 19.
    env_ref.TGWStrategicAI._v2_c_targets_ready = false
    local m = env_ref.TGWStrategicAI:CanMoveCorps(
        env_ref.TGWStrategicAI.OwnedRegions,
        2,
        1,
        env_ref.TGWStrategicAI.MOVEMENT_TYPE_AIRCRAFT,
        0
    )
    confirm(m == 0)

    -- Loaded-save migration: simulate a stock save lacking _v2_strat_schema / _v2_strat_installed.
    local env_save, st_save = make_strat_env({ gold = 2000 })
    local ai_s = env_save.TGWStrategicAI
    ai_s._v2_strat_schema = nil
    ai_s._v2_strat_installed = nil
    local migrated = false
    env_save.V2_BestAI_Strat_AttachWitness({
        on_migrated = function()
            migrated = true
        end,
    })
    env_save.UpdateAI()
    confirm(migrated == true and ai_s._v2_strat_schema == StratData.schema and ai_s._v2_strat_installed == true)

    -- Even if C++ signal still invoked stock OnAIClearedToStart directly after load, EndTurn + next round
    -- still updates cashflow via ensure_cashflow_for_round inside Purchase/BuildStructures.
    ai_s:EndTurn()
    ai_s.GameRound = 19
    st_save.gold = 2200
    ai_s:Purchase()
    confirm(ai_s._v2_c_cashflow_round == 19 and ai_s._v2_c_ema_drain > 0)
end

test_pure_cashflow_and_dynamic_limits()
test_pure_support_targets_and_building_roi()
test_wrapper_cash_floor_all_four_sinks_and_saveload()
test_support_stack_refusal_and_loaded_save_migration()
print('test_enemy_commander_strategic: PASS')
