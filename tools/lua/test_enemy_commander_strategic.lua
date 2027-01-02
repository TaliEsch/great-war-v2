-- Stage 6a + 6b Strategic Enemy Commander offline test suite (gq-ai-desk-3 Arm C + gq-ai-desk-4 Arm N).
-- Verifies V2/Core + V2/Store dispatch & validation, pure rules, FFI cdata/userdata HeatMap proxy + nil
-- HeatMap handling, maxed-structure rejection, espionage cost gating, nationality pass 1 vs 0,
-- zero Misc.GetDifficulty reads, single-loaded non-caching require safety, V2_BestAI_StratState
-- PG_Load re-hydration, async support-move non-latching, and legacy cpp_refused_stack save compatibility.

local fixture, confirm = dofile('tools/lua/harness.lua')
local root_lua = (arg[1] and arg[1] ~= '') and arg[1] or 'mod/Data/luaversions/current/lua/'
local load_mod, make_env = fixture((arg[2] or ''):match('.+'))

local function load_pure(rel_path)
    return load_mod(root_lua .. rel_path, make_env())
end

local Core = load_pure('V2/Core.lua')
local Store = load_pure('V2/Store.lua')
local Util = load_pure('V2/Util.lua')
local StratData = load_pure('V2/Mechanics/enemy_commander_strategicData.lua')
local StratRule = load_pure('V2/Mechanics/enemy_commander_strategic.lua')

local function make_non_table_proxy(backing)
    local proxy = newproxy(true)
    local mt = getmetatable(proxy)
    mt.__index = function(_, k)
        return backing[k]
    end
    return proxy
end

local function test_pure_core_store_and_rules()
    -- V2/Core + V2/Store validation and event transitions.
    confirm(StratRule.valid({}, StratData, 1, Util) == true)
    confirm(StratRule.valid({ bad_key = 1 }, StratData, 1, Util) == false)
    confirm(StratRule.valid({ combat_heat = { [-1] = 2 } }, StratData, 1, Util) == false)
    confirm(StratRule.valid({ combat_heat = { [19] = -0.5 } }, StratData, 1, Util) == false)
    confirm(StratRule.valid({}, StratData, -1, Util) == false)

    local noop = function() end
    local rt = {
        modules = { { rule = StratRule, data = StratData } },
        log = { result = noop, candidate = noop, ignored = noop, event = noop },
        core = Core,
        store = Store,
        util = Util,
        config = {
            enabled = true,
            effects = false,
            receipt = false,
            schema = 3,
            max_active = 2,
            max_round = 100,
            log_prefix = 'V2 strat ',
        },
    }
    rt.root = Store.start(rt, 0, nil, false)
    Core.dispatch(rt, rt.root, {
        kind = 'strat_cashflow',
        round = 0,
        payload = { gross = 1600, gold = 2400, chunk = 500, round = 1 },
    })
    local sd = rt.root.slots.enemy_commander_strategic.data
    confirm(sd.reserve_inf == 500 and sd.reserve_major == 800 and sd.econ_health == 1.0)

    Core.dispatch(
        rt,
        rt.root,
        { kind = 'strat_cashflow', round = 0, payload = { end_turn = true, gold = 1000 } }
    )
    confirm(rt.root.slots.enemy_commander_strategic.data.last_end_gold == 1000)

    -- External -1200g/t drain drops econ_health and raises ema_drain.
    Core.dispatch(rt, rt.root, {
        kind = 'strat_cashflow',
        round = 0,
        payload = { gross = 1600, gold = 1400, chunk = 500, round = 2 },
    })
    sd = rt.root.slots.enemy_commander_strategic.data
    confirm(sd.econ_health < 1.0 and sd.ema_drain > 700)

    Core.dispatch(rt, rt.root, {
        kind = 'strat_heat',
        round = 0,
        payload = {
            rows = {
                {
                    RegionID = 19,
                    AIOwned = true,
                    Fatigue = 1,
                    AttackedThisTurn = true,
                    CurStars = 2,
                    MaxStars = 4,
                },
            },
        },
    })
    confirm(rt.root.slots.enemy_commander_strategic.data.combat_heat[19] > 2.0)

    -- Dynamic limit rails: max_atk <= 12, min_def in [1, 2], infantry deficit zeroes luxury support builds.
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
    confirm(lim_big.max_atk == 12 and lim_big.min_def == 2 and lim_big.wait_turns == 0)

    local lim_def = StratRule.compute_dynamic_limits({
        inf_total = 8,
        front_count = 10,
        empty_fronts = 3,
        max_enemy_front = 4,
        sum_enemy_front = 20,
        front_def_need = 14,
    }, { balance = 600, assault_min = 500, desired_min = 1500 }, costs, ratios, 0.5, StratData)
    confirm(lim_def.min_def == 1 and lim_def.max_tanks == 0 and lim_def.max_arty == 0 and lim_def.max_air == 0)
end

local function test_pure_support_nationality_and_building_roi()
    -- Degenerate 1-active-front layout: rail = 3 caps at 3; rail = 0 ablation allows 10.
    local regions = {
        {
            Region = 19,
            FrontLine = true,
            Surrounded = false,
            Nationality = 0,
            Tanks = 0,
            Artillery = 0,
            Aircraft = 3,
        },
        {
            Region = 20,
            FrontLine = true,
            Surrounded = false,
            Nationality = 1,
            Tanks = 0,
            Artillery = 0,
            Aircraft = 7,
        },
    }
    local threat = { [19] = 5, [20] = 0 }
    local planned = { [19] = true }
    local capped = StratRule.compute_support_targets(regions, threat, planned, 2.5, 0.5, 3)
    confirm(capped.air[19] == 3)
    local m_cap, r_cap = StratRule.can_move_support(regions[2], regions[1], capped.air, planned, 7, 3, 7, 0, 1)
    confirm(m_cap == 0 and r_cap == 'dest at dynamic cap')

    -- Nationality check: nat_check == 1 blocks cross-nationality move (0 vs 1 with French=1); nat_check == 0 allows.
    local uncapped = StratRule.compute_support_targets(regions, threat, planned, 2.5, 0.5, 0)
    local m_nat1, r_nat1 =
        StratRule.can_move_support(regions[2], regions[1], uncapped.air, planned, 7, 3, 7, 1, 1)
    confirm(m_nat1 == 0 and r_nat1 == 'region nationalities do not match.')
    local m_nat0 = StratRule.can_move_support(regions[2], regions[1], uncapped.air, planned, 7, 3, 7, 0, 1)
    confirm(m_nat0 == 1)

    -- Building ROI scorer rejects same-or-lower tier (next_lvl <= cur_lvl), surrounded/rear, and zero-value offers.
    local ctx = {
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
    local sc_dep, ess = StratRule.score_building_candidate(ctx, StratData)
    confirm(sc_dep > 0 and ess == true)

    -- Already-built max-tier Hospital (cur_lvl == 3, next_lvl == 3) MUST return <= 0!
    ctx.category = 'Hospital'
    ctx.cost = 500
    ctx.cur_lvl = 3
    ctx.next_lvl = 3
    confirm(StratRule.score_building_candidate(ctx, StratData) < 0)

    ctx.cur_lvl = 0
    ctx.next_lvl = 1
    confirm(StratRule.score_building_candidate(ctx, StratData) > 0)
    for _, skipped in ipairs({ 'Garage', 'Airfield', 'Canteen', 'SafeHouse' }) do
        ctx.category = skipped
        confirm(StratRule.score_building_candidate(ctx, StratData) <= 0, 'expected skip for ' .. skipped)
    end
end

local function make_stock_process_tech_tree(state)
    return function(self)
        state.stock_process_tech_calls = (state.stock_process_tech_calls or 0) + 1
        if self.CampaignNumber == 6 then
            self.EnforcedTechProgression = true
        end
        self.TechTreeBuildOrder = { 'TECH_NODE_STORAGE_AND_PRESERVATION_1', 'TECH_NODE_ELITE_TRAINING_1' }
    end
end

local function make_strat_state(o)
    return {
        gold = o.gold or 2500,
        supply = o.supply or 1600,
        built = {},
        espionage_calls = 0,
        conversions = 0,
        allow_convert = o.allow_convert ~= false,
        require_counts = {},
        corps_counts = o.corps_counts or {
            [19] = { Infantry = 5, Tank = 1, Artillery = 1, Aircraft = 1 },
            [20] = { Infantry = 4, Tank = 0, Artillery = 0, Aircraft = 2 },
        },
        cpp_allow_stack = o.cpp_allow_stack ~= false,
        structures = o.structures or { [19] = {}, [20] = {} },
        buildable_structures = o.buildable_structures or {},
        espionage_cost = o.espionage_cost or 300,
        -- Model real build-17044257 C++ static-buffer FFI semantics (proven by P225a):
        -- _Count returns 0 unless the matching _List call populated the buffer first.
        buf_obj_cat = nil,
        buf_struct_rid = nil,
        buf_reg_struct_rid = nil,
    }
end

local function make_strat_env(opts)
    local o = opts or {}
    local env = make_env()
    local state = make_strat_state(o)

    env.Misc = {
        GetDifficulty = function()
            error('Misc.GetDifficulty must not be called by Stage 6a+6b')
        end,
    }
    env.PGGame = {
        Get_Object_Attribute_Value = function(_, attr)
            return attr == 'StrategicResourcesPerTurn' and 1000 or 0
        end,
        Char_Ptr_To_LuaString = function(s)
            return tostring(s)
        end,
    }
    env.PGAI = {
        AIUtilStrategic_Get_Buildable_Object_List_Count = function(cat)
            return state.buf_obj_cat == cat and 1 or 0
        end,
        AIUtilStrategic_Get_Buildable_Object_List = function(cat)
            state.buf_obj_cat = cat
            local costs = { Infantry = 100, Tank = 800, Artillery = 900, Aircraft = 600 }
            return { [0] = { BuildCost = costs[cat] or 100 } }
        end,
        AIUtilStrategic_Get_Region_Corps_Type_Count = function(rid, cat)
            local row = state.corps_counts[rid]
            return row and row[cat] or 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List_Count = function(rid)
            if state.buf_struct_rid ~= rid then
                return 0
            end
            local list = state.buildable_structures[rid]
            return list and #list or 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List = function(rid)
            state.buf_struct_rid = rid
            local list = state.buildable_structures[rid] or {}
            local zero = {}
            for i = 1, #list do
                zero[i - 1] = list[i]
            end
            return o.proxy_lists and make_non_table_proxy(zero) or zero
        end,
        AIUtilStrategic_Get_Region_Structures_Count = function(rid)
            if state.buf_reg_struct_rid ~= rid then
                return 0
            end
            local list = state.structures[rid]
            return list and #list or 0
        end,
        AIUtilStrategic_Get_Region_Structures = function(rid)
            state.buf_reg_struct_rid = rid
            local list = state.structures[rid] or {}
            local zero = {}
            for i = 1, #list do
                zero[i - 1] = list[i]
            end
            return o.proxy_lists and make_non_table_proxy(zero) or zero
        end,
        AIUtilStrategic_Convert_Resources_To_Supply = function(amt)
            if not state.allow_convert then
                return false
            end
            state.gold = state.gold - amt
            state.supply = state.supply + amt
            state.conversions = state.conversions + 1
            return true
        end,
        AIUtilStrategic_Get_Espionage_Mission_Resource_Cost = function()
            return state.espionage_cost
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

    local raw_hm = {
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
    -- Use non-table userdata proxy when o.proxy_heatmap is true (models real engine LuaJIT FFI cdata!).
    local heatmap = o.nil_heatmap and nil or (o.proxy_heatmap and make_non_table_proxy(raw_hm) or raw_hm)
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
        NationalityFrench = 1,
        TYPE_INFANTRY = 'Infantry',
        TYPE_TANK = 'Tank',
        TYPE_ARTILLERY = 'Artillery',
        TYPE_AIRCRAFT = 'Aircraft',
        MOVEMENT_TYPE_AIRCRAFT = 4,
        MOVEMENT_TYPE_ARTILLERY = 3,
        MOVEMENT_TYPE_TANKS = 2,
        MOVEMENT_TYPE_INFANTRY = 1,
        ESPIONAGE_TYPE_REGION_INTEL = 1,
        ESPIONAGE_TYPE_ARMY_INTEL = 2,
        ESPIONAGE_TYPE_COUNTER_INTEL = 3,
        ESPIONAGE_TYPE_THEFT = 4,
        ESPIONAGE_TYPE_SABOTAGE = 5,
        GameRound = o.game_round or 18,
        CampaignNumber = o.campaign_num or 4,
        FactionType = o.faction_type or 12,
        EnforcedTechProgression = true,
        TechTreeBuildOrder = {},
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
                Nationality = 0,
                Tanks = 1,
                Artillery = 1,
                Aircraft = 1,
                MovableAircraft = 0,
            },
            {
                Region = 20,
                FrontLine = true,
                Surrounded = false,
                Nationality = o.src_nat or 0,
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
                if raw_hm[i].RegionID == rid then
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
        ProcessTechTree = make_stock_process_tech_tree(state),
        OnAIClearedToStart = function(_, _) end,
        EndTurn = function() end,
        PlanAttacks = function() end,
        ConductEspionage = function()
            state.espionage_calls = state.espionage_calls + 1
        end,
        CanMoveCorps = function(_, _, _, _, _, _)
            return 1
        end,
        ConductMovement = function(self)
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
    local orig_update = function() end
    env.InitializeAI = function(_, _) end
    env.UpdateAI = orig_update
    state.orig_update = orig_update
    -- Match build-17044257 Sandbox:restricted_require: NEVER cache module tables, always re-execute load_mod!
    env.require = function(name)
        state.require_counts[name] = (state.require_counts[name] or 0) + 1
        if name == 'AI.TGWStrategicAI' then
            return true
        end
        local sub_env = make_env()
        sub_env.require = env.require
        return load_mod(root_lua .. string.gsub(name, '%.', '/') .. '.lua', sub_env)
    end
    load_mod(root_lua .. 'AI/V2_BestAI_Strategic.lua', env)
    return env, state
end

local function test_cdata_proxy_maxed_structures_espionage_and_noncaching_require()
    -- Non-table HeatMap & structure list proxies (models real engine LuaJIT FFI cdata!).
    local env, state = make_strat_env({
        gold = 2200,
        supply = 2000,
        proxy_heatmap = true,
        proxy_lists = true,
        espionage_cost = 300,
        structures = {
            [19] = {
                -- Maxed Hospital already built on region 19: MUST NOT be re-offered or rebuilt!
                { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_03', Category = 'Hospital', BuildCompleted = true },
            },
            [20] = {},
        },
        build_costs = {
            CORPS_SIEGE = 900,
            CORPS_INF = 100,
            STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01 = 400,
            STRATEGIC_STRUCTURE_HOSPITAL_03 = 500,
            STRATEGIC_STRUCTURE_HOSPITAL_01 = 500,
        },
        buildable_structures = {
            [19] = {
                { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_03', Category = 'Hospital', BuildCost = 500 },
                { Name = 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01', Category = 'SupplyDepot', BuildCost = 400 },
            },
            [20] = {
                { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_01', Category = 'Hospital', BuildCost = 500 },
            },
        },
    })
    env.InitializeAI(1, 'CENTRAL_POWERS')
    local ai = env.TGWStrategicAI
    confirm(type(ai.HeatMap) == 'userdata')

    -- Stock UpdateAI must remain untouched (zero per-frame override) and every dependency loaded ONCE only.
    confirm(env.UpdateAI == state.orig_update)
    confirm(state.require_counts['AI.V2_Strategies.V2_AI_Strategic'] == 1)

    -- Verify V2/Store slot holds validated cashflow (gross=1560 -> reserve_inf=500, reserve_major=780).
    local root = env.V2_BestAI_Strat_StoreRoot()
    local sd = root.slots.enemy_commander_strategic.data
    confirm(sd.reserve_inf == 500 and sd.reserve_major == 780)
    -- Verify ZERO _v2_c_* fields polluted stock TGWStrategicAI.
    confirm(ai._v2_c_reserve_major == nil and ai._v2_n_combat_heat == nil)

    -- Confirm build-17044257 stateful-buffer stand-in returns 0 if _Count is queried before _List!
    confirm(env.PGAI.AIUtilStrategic_Get_Buildable_Structure_List_Count(19) == 0)
    confirm(env.PGAI.AIUtilStrategic_Get_Region_Structures_Count(19) == 0)

    -- BuildStructures over userdata HeatMap proxy: builds Depot I on 19, SKIPS already-built Hospital_03 on 19!
    ai:BuildStructures()
    confirm(#state.built >= 1 and #state.built <= 2)
    confirm(state.built[1].name == 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01')
    for i = 1, #state.built do
        confirm(
            not (state.built[i].region == 19 and state.built[i].name == 'STRATEGIC_STRUCTURE_HOSPITAL_03'),
            'already-built max-tier Hospital_03 must not be rebuilt'
        )
    end

    -- Espionage cost gating: reserve_major=780, mission cost=300 -> gold=950 (950-300=650 < 780) MUST block;
    -- gold=1100 (1100-300=800 >= 780) MUST allow!
    state.gold = 950
    ai:ConductEspionage()
    confirm(state.espionage_calls == 0)
    state.gold = 1100
    ai:ConductEspionage()
    confirm(state.espionage_calls == 1)

    -- PurchaseUnits FIFO skip: at 1500g, skips 900g siege (1500-900=600 < 780), buys both 100g inf -> 1300g.
    state.gold = 1500
    state.built = {}
    ai.CorpsShoppingList = { 'CORPS_SIEGE', 'CORPS_INF', 'CORPS_INF' }
    ai.CorpsShoppingListPrices = { 900, 100, 100 }
    ai:PurchaseUnits()
    confirm(state.gold == 1300 and #state.built == 2)

    -- ConvertCurrencyToSupply checks return value: refused conversion leaves gold & supply untouched!
    state.allow_convert = false
    state.gold = 1100
    state.supply = 400
    ai:ConvertCurrencyToSupply()
    confirm(state.conversions == 0 and state.gold == 1100 and state.supply == 400)
    confirm(ai.StrategicGoldBalance == 1100 and ai.StrategicSupplyBalance == 400)

    -- Confirmed conversion respects low-supply reserve_inf (500) and resyncs via UpdateCurrency.
    state.allow_convert = true
    ai:ConvertCurrencyToSupply()
    confirm(state.conversions == 1 and state.gold == 600 and state.supply == 900)
    confirm(ai.StrategicGoldBalance == 600 and ai.StrategicSupplyBalance == 900)

    -- Confirm NO module was re-required during any runtime callback (build-17044257 non-caching safety).
    confirm(state.require_counts['AI.V2_Strategies.V2_AI_Strategic'] == 1)
    confirm(state.require_counts['V2.Core'] == 1)

    -- Nil HeatMap with nonzero HeatMapSize (post-reload before first heatmap) must NOT error
    -- AND must preserve any previously persisted combat_heat entries!
    local env_nil = make_strat_env({ nil_heatmap = true })
    env_nil.InitializeAI(1, 'CENTRAL_POWERS')
    env_nil.TGWStrategicAI:BuildStructures()
    env_nil.TGWStrategicAI:ConductMovement()
    confirm(env_nil.V2_BestAI_Strat_StoreRoot() ~= nil)
    -- Seed combat_heat on a valid HeatMap, then clear HeatMap to nil and confirm heat is preserved.
    local env_keep = make_strat_env({ gold = 2500, supply = 2000 })
    env_keep.InitializeAI(1, 'CENTRAL_POWERS')
    env_keep.TGWStrategicAI:BuildStructures()
    local heat_before =
        env_keep.V2_BestAI_Strat_StoreRoot().slots.enemy_commander_strategic.data.combat_heat[19]
    confirm(heat_before ~= nil and heat_before > 0)
    env_keep.TGWStrategicAI.HeatMap = nil
    env_keep.TGWStrategicAI:BuildStructures()
    local heat_after = env_keep.V2_BestAI_Strat_StoreRoot().slots.enemy_commander_strategic.data.combat_heat[19]
    confirm(heat_after == heat_before)
end

local function test_full_map_150_region_heatmap_budget()
    -- Full-map 150-region HeatMap (149 stock Strategic_Regions.xml regions + margin) must stay well under
    -- V2/Util.lua's 2048-node util.copy budget without disabling enemy_commander_strategic, and omit cooled regions.
    local env_150 = make_strat_env({ gold = 2500, supply = 2000 })
    env_150.InitializeAI(1, 'CENTRAL_POWERS')
    local hm150 = {}
    for i = 0, 149 do
        hm150[i] = {
            RegionID = i + 1,
            AIOwned = (i % 2 == 0),
            FrontLine = (i < 20),
            Surrounded = false,
            Fatigue = (i == 0) and 1 or 0,
            AttackedThisTurn = (i == 2),
            CurStars = (i == 4) and 2 or 3,
            MaxStars = 3,
            Corps = 3,
        }
    end
    env_150.TGWStrategicAI.HeatMap = hm150
    env_150.TGWStrategicAI.HeatMapSize = 150
    env_150.TGWStrategicAI:BuildStructures()
    local slot150 = env_150.V2_BestAI_Strat_StoreRoot().slots.enemy_commander_strategic
    confirm(slot150.disabled ~= true)
    confirm(slot150.data.combat_heat[1] ~= nil and slot150.data.combat_heat[1] > 0)
    confirm(slot150.data.combat_heat[3] ~= nil and slot150.data.combat_heat[3] > 0)
    confirm(slot150.data.combat_heat[5] ~= nil and slot150.data.combat_heat[5] > 0)
    confirm(slot150.data.combat_heat[2] == nil and slot150.data.combat_heat[10] == nil)
end

local function test_support_stack_async_nationality_and_pg_load_restore()
    -- Case A: Async Move_Corps leaves live_corps unchanged at +0ms (build 17044257 queues moves ~170ms later).
    -- ConductMovement must NOT latch rail down to 1; subsequent turns keep rail = 3/type/region.
    local env_async = make_strat_env({ cpp_allow_stack = false, proxy_heatmap = true })
    env_async.InitializeAI(1, 'CENTRAL_POWERS')
    env_async.TGWStrategicAI:ConductMovement()
    confirm(#env_async.TGWStrategicAI.MovementOrders == 1)
    confirm(env_async.V2_BestAI_Strat_StoreRoot().slots.enemy_commander_strategic.data.cpp_refused_stack == nil)
    env_async.TGWStrategicAI:ConductMovement()
    confirm(#env_async.TGWStrategicAI.MovementOrders == 1)
    local m = env_async.TGWStrategicAI:CanMoveCorps(
        env_async.TGWStrategicAI.OwnedRegions,
        2,
        1,
        env_async.TGWStrategicAI.MOVEMENT_TYPE_AIRCRAFT,
        0
    )
    confirm(m == 1)

    -- Nationality pass 1 vs pass 0 on wrapper CanMoveCorps (region 20 nat=1 -> region 19 nat=0, French=1).
    local env_nat = make_strat_env({ src_nat = 1 })
    env_nat.InitializeAI(1, 'CENTRAL_POWERS')
    local m1 = env_nat.TGWStrategicAI:CanMoveCorps(
        env_nat.TGWStrategicAI.OwnedRegions,
        2,
        1,
        env_nat.TGWStrategicAI.MOVEMENT_TYPE_AIRCRAFT,
        1
    )
    local m0 = env_nat.TGWStrategicAI:CanMoveCorps(
        env_nat.TGWStrategicAI.OwnedRegions,
        2,
        1,
        env_nat.TGWStrategicAI.MOVEMENT_TYPE_AIRCRAFT,
        0
    )
    confirm(m1 == 0 and m0 == 1)

    -- PG_Load-style global restoration: copy plain V2_BestAI_StratState via Util.copy (plus legacy
    -- cpp_refused_stack = true from pre-fix saves) into a brand-new VM and confirm Store.start(..., saved, true)
    -- re-hydrates cashflow cleanly and still allows rail = 3 support stacking.
    local saved_plain = Util.copy(env_async.V2_BestAI_StratState)
    saved_plain.root.slots.enemy_commander_strategic.data.cpp_refused_stack = true
    local env_reload = make_strat_env({ proxy_heatmap = true })
    env_reload.V2_BestAI_StratState = saved_plain
    local restored_sd = env_reload.V2_BestAI_Strat_StoreRoot().slots.enemy_commander_strategic.data
    confirm(restored_sd.reserve_major == 780)
    env_reload.InitializeAI(1, 'CENTRAL_POWERS')
    env_reload.V2_BestAI_StratState = saved_plain
    env_reload.TGWStrategicAI:ConductMovement()
    confirm(#env_reload.TGWStrategicAI.MovementOrders == 1)
end

local function test_stage6_witness_receipts()
    local extracted = (arg[1] and arg[1] ~= '') and true or false
    local env, state = make_strat_env({
        gold = 2500,
        supply = 2000,
        proxy_heatmap = true,
        proxy_lists = true,
        cpp_allow_stack = false,
        build_costs = {
            STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01 = 400,
            STRATEGIC_STRUCTURE_HOSPITAL_01 = 500,
        },
        buildable_structures = {
            [19] = {
                { Name = 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01', Category = 'SupplyDepot', BuildCost = 400 },
            },
            [20] = { { Name = 'STRATEGIC_STRUCTURE_HOSPITAL_01', Category = 'Hospital', BuildCost = 500 } },
        },
    })
    local seen = {}
    if not extracted then
        local w_mod = load_mod('tools/lua/V2_TESTAiStage6.lua', make_env())
        env.V2_BestAI_Strat_AttachWitness(w_mod.create(function(name)
            seen[name] = true
            return true
        end))
    end
    env.InitializeAI(1, 'CENTRAL_POWERS')
    local ai = env.TGWStrategicAI
    ai.OnAIClearedToStart(nil, { self = ai })
    ai:BuildStructures()
    ai:ConductMovement()
    ai:EndTurn()
    -- Simulate PG_Load restore into a second VM with the witness attached.
    local saved_plain = Util.copy(env.V2_BestAI_StratState)
    local env2, state2 = make_strat_env({ proxy_heatmap = true })
    if not extracted then
        local w_mod2 = load_mod('tools/lua/V2_TESTAiStage6.lua', make_env())
        env2.V2_BestAI_Strat_AttachWitness(w_mod2.create(function(name)
            seen[name] = true
            return true
        end))
    end
    env2.V2_BestAI_StratState = saved_plain
    env2.TGWStrategicAI.OnAIClearedToStart(nil, { self = env2.TGWStrategicAI })

    local expected = {
        'AI.V2_TEST6_strat_init',
        'AI.V2_TEST6_strat_turn_1',
        'AI.V2_TEST6_strat_end_turn',
        'AI.V2_TEST6_strat_floor_ok',
        'AI.V2_TEST6_strat_atk_cap_ok',
        'AI.V2_TEST6_strat_built_depot',
        'AI.V2_TEST6_strat_built_cap2',
        'AI.V2_TEST6_strat_reload_ok',
    }
    for i = 1, #expected do
        local key = expected[i]
        if extracted then
            local hit = (state.require_counts[key] or 0) + (state2.require_counts[key] or 0)
            local ack = (state.require_counts[key .. '_ack'] or 0) + (state2.require_counts[key .. '_ack'] or 0)
            confirm(hit >= 1 and ack >= 1, 'missing extracted paired receipt: ' .. key)
        else
            confirm(seen[key] == true, 'missing witness receipt: ' .. key)
        end
    end
    -- Verify min_def drift outside [1, 2] triggers strat_cap_fault in V2_TESTAiStage6.
    local drift_seen = {}
    local drift_w = load_mod(
        extracted and (root_lua .. 'AI/V2_TESTAiStage6.lua') or 'tools/lua/V2_TESTAiStage6.lua',
        make_env()
    ).create(function(name)
        drift_seen[name] = true
        return true
    end)
    drift_w.on_turn_cleared({ Behavior_MaximumAttackCorps = 10, Behavior_MinimumDefenseCorps = 3 }, {})
    confirm(drift_seen['AI.V2_TEST6_strat_cap_fault'] == true)
end

test_pure_core_store_and_rules()
test_pure_support_nationality_and_building_roi()
test_cdata_proxy_maxed_structures_espionage_and_noncaching_require()
test_full_map_150_region_heatmap_budget()
test_support_stack_async_nationality_and_pg_load_restore()
if arg[3] ~= 'front' then
    test_stage6_witness_receipts()
end
local function test_patch13_victory_signal_hook()
    local env = make_strat_env({ gold = 5000, supply = 2000 })
    env.TGWStrategicAI.GameOver = false
    env.TGWStrategicAI.OnStrategicVictoryDetected({ winner = 1 }, { self = env.TGWStrategicAI })
    confirm(env.TGWStrategicAI.GameOver == true)
end

local function test_patch14_supply_1000g_fallback()
    local env, state = make_strat_env({ gold = 5000, supply = 200 })
    local calls = {}
    env.PGAI.AIUtilStrategic_Convert_Resources_To_Supply = function(amt)
        calls[#calls + 1] = amt
        if amt < 1000 then
            return false
        end
        state.gold = state.gold - amt
        state.supply = state.supply + 800
        return true
    end
    env.TGWStrategicAI:ConvertCurrencyToSupply()
    confirm(calls[1] == 500 and calls[2] == 1000 and calls[3] == 1000 and state.supply >= 1800)
    -- Verify floor_g still blocks the 1000g fallback when gold - 1000 < floor_g.
    local env2, state2 = make_strat_env({ gold = 1400, supply = 200 })
    local calls2 = {}
    env2.PGAI.AIUtilStrategic_Convert_Resources_To_Supply = function(amt)
        calls2[#calls2 + 1] = amt
        return amt >= 1000
    end
    env2.TGWStrategicAI:ConvertCurrencyToSupply()
    confirm(#calls2 == 1 and calls2[1] == 500 and state2.supply == 200)
end

local function test_patch08_phantom_priority_assault()
    local env = make_strat_env({ gold = 5000, supply = 2000 })
    local ai = env.TGWStrategicAI
    local fronts_map = { [70] = { 28 } }
    ai.EnemyRegions = { { Region = 62, Priority = 0.01 }, { Region = 70, Priority = 0.5 } }
    ai.AssaultsPlanned = {}
    ai.PriorityAssaultPlanned = true
    ai.Get_Region_Fronts = function(_, r)
        return fronts_map[r] or {}
    end
    ai.CanConductAssault = function()
        return true
    end
    ai:PlanAttacks()
    confirm(#ai.AssaultsPlanned == 1 and ai.AssaultsPlanned[1].DefendingRegion == 70)
    confirm(ai.PriorityAssaultPlanned == false)
    -- All-unreachable case still clears PriorityAssaultPlanned with zero planned assaults.
    ai.AssaultsPlanned = {}
    ai.PriorityAssaultPlanned = true
    fronts_map = {}
    ai:PlanAttacks()
    confirm(#ai.AssaultsPlanned == 0 and ai.PriorityAssaultPlanned == false)
    -- AssaultPause > 0 with PreviousPriorityTarget == 0 blocks fallback planning.
    ai.AssaultsPlanned = {}
    ai.PriorityAssaultPlanned = true
    ai.AssaultPause = 1
    ai.PreviousPriorityTarget = 0
    fronts_map = { [70] = { 28 } }
    ai:PlanAttacks()
    confirm(#ai.AssaultsPlanned == 0 and ai.PriorityAssaultPlanned == false)
    -- Non-empty AssaultsPlanned still clears stale PriorityAssaultPlanned before orig_plan_attacks.
    ai.AssaultPause = 0
    ai.AssaultsPlanned = { { AttackingRegion = 28, DefendingRegion = 70 } }
    ai.PriorityAssaultPlanned = true
    ai:PlanAttacks()
    confirm(#ai.AssaultsPlanned == 1 and ai.PriorityAssaultPlanned == false)
end

local function test_patch09_bare_launchpad_depot()
    local bare = {
        category = 'SupplyDepot',
        frontline = true,
        surrounded = false,
        is_planned_atk = true,
        cur_lvl = 0,
        next_lvl = 1,
        existing_count = 0,
        cost = 600,
        my_inf = 10,
        my_tanks = 0,
        my_arty = 0,
        my_air = 0,
        total_corps = 10,
        planned_target_corps = 2,
        enemy_max_inf = 2,
        enemy_air = 0,
        sup_bank = 2000,
        heat = 0,
        fatigue = 0,
        stars_lost = 0,
        game_round = 10,
        depot_lvl = 0,
        conn_cnt = 4,
    }
    local sc, ess = StratRule.score_building_candidate(bare, StratData)
    confirm(sc > 0 and ess == false)
    bare.existing_count = 1
    local sc2 = StratRule.score_building_candidate(bare, StratData)
    confirm(sc2 < 0)
end

test_patch13_victory_signal_hook()
test_patch14_supply_1000g_fallback()
test_patch08_phantom_priority_assault()
test_patch09_bare_launchpad_depot()

local function test_patch10_can_move_corps_friendly_path()
    local env = make_strat_env({ gold = 5000, supply = 2000 })
    -- Region 99 is an unowned enemy bridge between 30 and 154; 154 -> 155 -> 156 is a 2-hop friendly chain.
    env.TGWStrategicAI.RegionConnections = {
        [28] = { 30 },
        [30] = { 28, 99 },
        [99] = { 30, 154 },
        [154] = { 99, 155 },
        [155] = { 154, 156 },
        [156] = { 155 },
    }
    local regs = {
        [1] = { Region = 28, FrontLine = true, Surrounded = false, Infantry = 4, MovableInfantry = 2 },
        [2] = { Region = 30, FrontLine = true, Surrounded = false, Infantry = 2, MovableInfantry = 1 },
        [3] = { Region = 154, FrontLine = true, Surrounded = false, Infantry = 0, MovableInfantry = 0 },
        [4] = { Region = 155, FrontLine = true, Surrounded = false, Infantry = 1, MovableInfantry = 0 },
        [5] = { Region = 156, FrontLine = true, Surrounded = false, Infantry = 1, MovableInfantry = 0 },
    }
    local ok, why = env.TGWStrategicAI:CanMoveCorps(regs, 1, 3, env.TGWStrategicAI.MOVEMENT_TYPE_INFANTRY, 0)
    confirm(ok == 0 and why == 'no friendly path')
    confirm(StratRule.has_friendly_path(regs, env.TGWStrategicAI.RegionConnections, 28, 154) == false)
    confirm(StratRule.has_friendly_path(regs, env.TGWStrategicAI.RegionConnections, 154, 156) == true)
end

local function test_patch11_global_inf_deficit()
    local lim = StratRule.compute_dynamic_limits(
        {
            front_count = 10,
            inf_total = 25,
            max_enemy_front = 4,
            sum_enemy_front = 20,
            front_def_need = 15,
            empty_fronts = 1,
        },
        { balance = 2000, assault_min = 400, desired_min = 1500 },
        { inf = 300, tank = 600, arty = 500, air = 500 },
        { def_ratio = 0.5, pri_mult = 2.5, min_attack_corps = 3 },
        1.0,
        StratData
    )
    confirm(lim.max_tanks > 0 and lim.max_arty > 0 and lim.max_air > 0)
end

local function test_patch12_hamilton_support_apportionment()
    local regs =
        { { Region = 1, FrontLine = false, Surrounded = false, Tanks = 7, Artillery = 6, Aircraft = 6 } }
    local threat = {}
    for i = 2, 19 do
        regs[#regs + 1] =
            { Region = i, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 }
        threat[i] = (i % 3) + 1
    end
    local caps =
        StratRule.compute_support_targets(regs, threat, { [2] = true, [3] = true, [4] = true }, 2.5, 0.5, 3)
    local st, sa, sf = 0, 0, 0
    for i = 2, 19 do
        confirm(caps.tanks[i] <= 3 and caps.arty[i] <= 3 and caps.air[i] <= 3)
        st, sa, sf = st + caps.tanks[i], sa + caps.arty[i], sf + caps.air[i]
    end
    confirm(st == 7 and sa == 6 and sf == 6)
    -- Also exercise assigned > total trim branch with unequal weights.
    local caps_trim = StratRule.compute_support_targets({
        { Region = 1, FrontLine = false, Surrounded = false, Tanks = 1, Artillery = 0, Aircraft = 0 },
        { Region = 2, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
        { Region = 3, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
        { Region = 4, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
    }, { [2] = 1, [3] = 3, [4] = 2 }, { [2] = true, [3] = true, [4] = true }, 2.5, 0.5, 3)
    confirm((caps_trim.tanks[2] + caps_trim.tanks[3] + caps_trim.tanks[4]) == 1)
    confirm(caps_trim.tanks[3] == 1)
    -- Verify rounded-up attacker (exact<1, rem<0) does not outrank heavier attacker (exact>1, rem>0).
    local caps_rem = StratRule.compute_support_targets({
        { Region = 1, FrontLine = false, Surrounded = false, Tanks = 3, Artillery = 0, Aircraft = 0 },
        { Region = 2, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
        { Region = 3, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
        { Region = 4, FrontLine = true, Surrounded = false, Tanks = 0, Artillery = 0, Aircraft = 0 },
    }, { [2] = 2, [3] = 4, [4] = 1 }, { [2] = true, [3] = true }, 2.5, 0.5, 3)
    confirm(caps_rem.tanks[3] == 2 and caps_rem.tanks[2] == 1 and caps_rem.tanks[4] == 0)
end

test_patch10_can_move_corps_friendly_path()
test_patch11_global_inf_deficit()
test_patch12_hamilton_support_apportionment()

local TECH_PREREQS = {
    TECH_NODE_FLIGHT_TECHNOLOGY_1 = {},
    TECH_NODE_INTELLIGENCE_WARFARE_1 = {},
    TECH_NODE_MOBILE_ARTILLERY_1 = {},
    TECH_NODE_RIFLEMAN_KIT_1 = {},
    TECH_NODE_STORAGE_AND_PRESERVATION_1 = {},
    TECH_NODE_TRENCH_ENGINEERING_1 = {},
    TECH_NODE_ADVANCED_ARTILLERY_1 = { 'TECH_NODE_MOBILE_ARTILLERY_1' },
    TECH_NODE_ADVANCED_THROTTLE_1 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_3' },
    TECH_NODE_AIR_SUPPORT_SYSTEM_1 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_1' },
    TECH_NODE_AIR_SUPPORT_SYSTEM_2 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_1', 'TECH_NODE_FLIGHT_TECHNOLOGY_2' },
    TECH_NODE_AIR_SUPPORT_SYSTEM_3 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_2', 'TECH_NODE_FLIGHT_TECHNOLOGY_3' },
    TECH_NODE_ARMOR_ADVANCEMENTS_1 = { 'TECH_NODE_MECHANIC_TEAM_2' },
    TECH_NODE_ARMOR_SUPPORT_1 = { 'TECH_NODE_MECHANIZED_WARFARE_2' },
    TECH_NODE_ARTILLERY_SPOTTING_1 = { 'TECH_NODE_SOURCED_MATERIALS_1', 'TECH_NODE_ADVANCED_ARTILLERY_1' },
    TECH_NODE_AUTOMATIC_WEAPONS_1 = { 'TECH_NODE_TRENCH_ENGINEERING_1' },
    TECH_NODE_AUTOMATIC_WEAPONS_2 = { 'TECH_NODE_AUTOMATIC_WEAPONS_1' },
    TECH_NODE_AUTOMATIC_WEAPONS_3 = { 'TECH_NODE_AUTOMATIC_WEAPONS_2' },
    TECH_NODE_BOMBER_IMPROVEMENTS_1 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_2', 'TECH_NODE_FLIGHT_TECHNOLOGY_2' },
    TECH_NODE_CARE_PACKAGES_1 = { 'TECH_NODE_RECRUITMENT_DRIVE_1', 'TECH_NODE_INTELLIGENCE_WARFARE_1' },
    TECH_NODE_CARE_PACKAGES_2 = { 'TECH_NODE_CARE_PACKAGES_1' },
    TECH_NODE_CARE_PACKAGES_3 = { 'TECH_NODE_CARE_PACKAGES_2' },
    TECH_NODE_CONTROLLED_SOBRIETY_1 = { 'TECH_NODE_MEDICAL_SCIENCE_1' },
    TECH_NODE_CONTROLLED_SOBRIETY_2 = { 'TECH_NODE_CONTROLLED_SOBRIETY_1' },
    TECH_NODE_CONTROLLED_SOBRIETY_3 = { 'TECH_NODE_CONTROLLED_SOBRIETY_2' },
    TECH_NODE_DEATH_FROM_BELOW_1 = { 'TECH_NODE_INDIRECT_FIRE_WEAPONRY_3' },
    TECH_NODE_DIGGING_IN_1 = { 'TECH_NODE_STAGING_AREA_2' },
    TECH_NODE_EFFICIENT_ORDERS_1 = { 'TECH_NODE_RECRUITMENT_DRIVE_2' },
    TECH_NODE_ELITE_TRAINING_1 = { 'TECH_NODE_TRANSPORTABLE_EXPLOSIVES_2' },
    TECH_NODE_ENEMY_INSPIRATION_1 = { 'TECH_NODE_INTELLIGENCE_WARFARE_2' },
    TECH_NODE_ENGINE_UPGRADES_1 = { 'TECH_NODE_STRATEGIC_AIR_SUPPORT_1' },
    TECH_NODE_FACTORY_CONSTRUCTION_1 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_2' },
    TECH_NODE_FACTORY_CONSTRUCTION_2 = {
        'TECH_NODE_STORAGE_AND_PRESERVATION_3',
        'TECH_NODE_FACTORY_CONSTRUCTION_1',
    },
    TECH_NODE_FACTORY_CONSTRUCTION_3 = {
        'TECH_NODE_STORAGE_AND_PRESERVATION_5',
        'TECH_NODE_FACTORY_CONSTRUCTION_2',
    },
    TECH_NODE_FIELD_DETERRENTS_1 = { 'TECH_NODE_TRENCH_ENGINEERING_1' },
    TECH_NODE_FIELD_DETERRENTS_2 = { 'TECH_NODE_FIELD_DETERRENTS_1' },
    TECH_NODE_FIELD_DETERRENTS_3 = { 'TECH_NODE_FIELD_DETERRENTS_2' },
    TECH_NODE_FIELD_ORDERS_ROLLING_BARRAGE_1 = { 'TECH_NODE_MOBILE_ARTILLERY_3' },
    TECH_NODE_FIELD_ORDERS_SMOKE_ROUNDS_1 = { 'TECH_NODE_MOBILE_ARTILLERY_3' },
    TECH_NODE_FILTER_TECHNOLOGY_1 = { 'TECH_NODE_MEDICAL_SCIENCE_2' },
    TECH_NODE_FILTER_TECHNOLOGY_2 = { 'TECH_NODE_FILTER_TECHNOLOGY_1' },
    TECH_NODE_FILTER_TECHNOLOGY_3 = { 'TECH_NODE_FILTER_TECHNOLOGY_2' },
    TECH_NODE_FLAME_WARFARE_1 = { 'TECH_NODE_ELITE_TRAINING_1' },
    TECH_NODE_FLIGHT_TECHNOLOGY_2 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_1' },
    TECH_NODE_FLIGHT_TECHNOLOGY_3 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_2' },
    TECH_NODE_FUEL_EFFICIENCY_1 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_3' },
    TECH_NODE_GAS_SHELLS_1 = { 'TECH_NODE_MOBILE_ARTILLERY_1' },
    TECH_NODE_GAS_WEAPONRY_1 = { 'TECH_NODE_GAS_SHELLS_1', 'TECH_NODE_INDIRECT_FIRE_WEAPONRY_3' },
    TECH_NODE_GAS_WEAPONRY_2 = { 'TECH_NODE_GAS_WEAPONRY_1' },
    TECH_NODE_GAS_WEAPONRY_3 = { 'TECH_NODE_GAS_WEAPONRY_2' },
    TECH_NODE_GAS_WEAPONRY_4 = { 'TECH_NODE_GAS_WEAPONRY_3' },
    TECH_NODE_HARDENED_HEARTS_1 = { 'TECH_NODE_CONTROLLED_SOBRIETY_2' },
    TECH_NODE_HISTORIC_REGIONS_1 = { 'TECH_NODE_INTELLIGENCE_WARFARE_3' },
    TECH_NODE_INDIRECT_FIRE_WEAPONRY_1 = { 'TECH_NODE_TRENCH_ENGINEERING_1' },
    TECH_NODE_INDIRECT_FIRE_WEAPONRY_2 = { 'TECH_NODE_INDIRECT_FIRE_WEAPONRY_1' },
    TECH_NODE_INDIRECT_FIRE_WEAPONRY_3 = { 'TECH_NODE_INDIRECT_FIRE_WEAPONRY_2' },
    TECH_NODE_INDUSTRIAL_SUPPORT_1 = { 'TECH_NODE_LUXURY_PROPAGANDA_1' },
    TECH_NODE_INTELLIGENCE_WARFARE_2 = { 'TECH_NODE_INTELLIGENCE_WARFARE_1' },
    TECH_NODE_INTELLIGENCE_WARFARE_3 = { 'TECH_NODE_INTELLIGENCE_WARFARE_2' },
    TECH_NODE_INTELLIGENCE_WARFARE_4 = { 'TECH_NODE_INTELLIGENCE_WARFARE_3' },
    TECH_NODE_INTELLIGENCE_WARFARE_5 = { 'TECH_NODE_INTELLIGENCE_WARFARE_4' },
    TECH_NODE_INTERRUPTER_GEAR_1 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_1', 'TECH_NODE_AUTOMATIC_WEAPONS_1' },
    TECH_NODE_LUXURY_PROPAGANDA_1 = { 'TECH_NODE_CARE_PACKAGES_1' },
    TECH_NODE_LUXURY_PROPAGANDA_2 = { 'TECH_NODE_INDUSTRIAL_SUPPORT_1' },
    TECH_NODE_LUXURY_PROPAGANDA_3 = { 'TECH_NODE_LUXURY_PROPAGANDA_2' },
    TECH_NODE_MECHANIC_TEAM_1 = { 'TECH_NODE_MECHANIZED_WARFARE_1' },
    TECH_NODE_MECHANIC_TEAM_2 = { 'TECH_NODE_MECHANIC_TEAM_1', 'TECH_NODE_MECHANIZED_WARFARE_2' },
    TECH_NODE_MECHANIC_TEAM_3 = { 'TECH_NODE_MECHANIC_TEAM_2' },
    TECH_NODE_MECHANIZED_WARFARE_1 = {
        'TECH_NODE_FACTORY_CONSTRUCTION_1',
        'TECH_NODE_MOBILE_ARTILLERY_3',
        'TECH_NODE_STAGING_AREA_1',
    },
    TECH_NODE_MECHANIZED_WARFARE_2 = { 'TECH_NODE_MECHANIZED_WARFARE_1' },
    TECH_NODE_MECHANIZED_WARFARE_3 = { 'TECH_NODE_MECHANIZED_WARFARE_2' },
    TECH_NODE_MEDICAL_SCIENCE_1 = { 'TECH_NODE_RIFLEMAN_KIT_1' },
    TECH_NODE_MEDICAL_SCIENCE_2 = { 'TECH_NODE_MEDICAL_SCIENCE_1' },
    TECH_NODE_MEDICAL_SCIENCE_3 = { 'TECH_NODE_MEDICAL_SCIENCE_2' },
    TECH_NODE_MISSION_PLAN_BALLOON_BUSTING_1 = { 'TECH_NODE_OBSERVATION_BALLOONS_1' },
    TECH_NODE_MISSION_PLAN_HARRASSMENT_1 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_2' },
    TECH_NODE_MOBILE_ARTILLERY_3 = { 'TECH_NODE_MOBILE_ARTILLERY_1' },
    TECH_NODE_NETWORK_IMPROVEMENTS_1 = { 'TECH_NODE_REGIONAL_ESPIONAGE_2' },
    TECH_NODE_OBSERVATION_BALLOONS_1 = { 'TECH_NODE_FLIGHT_TECHNOLOGY_1' },
    TECH_NODE_OBSERVATION_TRAINING_1 = { 'TECH_NODE_OBSERVATION_BALLOONS_1' },
    TECH_NODE_RECAST_SHELLS_1 = { 'TECH_NODE_ARTILLERY_SPOTTING_1' },
    TECH_NODE_RECRUITMENT_DRIVE_1 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_1' },
    TECH_NODE_RECRUITMENT_DRIVE_2 = {
        'TECH_NODE_STORAGE_AND_PRESERVATION_3',
        'TECH_NODE_RECRUITMENT_DRIVE_1',
    },
    TECH_NODE_RECRUITMENT_DRIVE_3 = {
        'TECH_NODE_STORAGE_AND_PRESERVATION_4',
        'TECH_NODE_RECRUITMENT_DRIVE_2',
    },
    TECH_NODE_REGIONAL_ESPIONAGE_1 = { 'TECH_NODE_INTELLIGENCE_WARFARE_1' },
    TECH_NODE_REGIONAL_ESPIONAGE_2 = {
        'TECH_NODE_REGIONAL_ESPIONAGE_1',
        'TECH_NODE_INTELLIGENCE_WARFARE_2',
    },
    TECH_NODE_REGIONAL_ESPIONAGE_3 = { 'TECH_NODE_REGIONAL_ESPIONAGE_2' },
    TECH_NODE_RIDE_ALONG_SERVICE_1 = { 'TECH_NODE_MECHANIC_TEAM_3' },
    TECH_NODE_RIFLEMAN_KIT_2 = { 'TECH_NODE_RIFLEMAN_KIT_1' },
    TECH_NODE_RIFLEMAN_KIT_3 = { 'TECH_NODE_RIFLEMAN_KIT_2' },
    TECH_NODE_SELF_PROTECTION_1 = { 'TECH_NODE_MISSION_PLAN_HARRASSMENT_1' },
    TECH_NODE_SNIPER_TRAINING_1 = { 'TECH_NODE_RIFLEMAN_KIT_2' },
    TECH_NODE_SOURCED_MATERIALS_1 = { 'TECH_NODE_TAXATION_AND_BONDS_1' },
    TECH_NODE_SPY_RECRUITMENT_1 = { 'TECH_NODE_REGIONAL_ESPIONAGE_3' },
    TECH_NODE_STAGING_AREA_1 = { 'TECH_NODE_TRENCH_ENGINEERING_2' },
    TECH_NODE_STAGING_AREA_2 = { 'TECH_NODE_STAGING_AREA_1' },
    TECH_NODE_STORAGE_AND_PRESERVATION_2 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_1' },
    TECH_NODE_STORAGE_AND_PRESERVATION_3 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_2' },
    TECH_NODE_STORAGE_AND_PRESERVATION_4 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_3' },
    TECH_NODE_STORAGE_AND_PRESERVATION_5 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_4' },
    TECH_NODE_STRATEGIC_AIR_SUPPORT_1 = { 'TECH_NODE_INTERRUPTER_GEAR_1' },
    TECH_NODE_STRATEGIC_AIR_SUPPORT_2 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_3', 'TECH_NODE_ENGINE_UPGRADES_1' },
    TECH_NODE_SUPPORT_STAFF_EFFICIENCY_1 = { 'TECH_NODE_AIR_SUPPORT_SYSTEM_1' },
    TECH_NODE_TAXATION_AND_BONDS_1 = { 'TECH_NODE_STORAGE_AND_PRESERVATION_1' },
    TECH_NODE_TAXATION_AND_BONDS_2 = { 'TECH_NODE_TAXATION_AND_BONDS_1' },
    TECH_NODE_TAXATION_AND_BONDS_3 = { 'TECH_NODE_TAXATION_AND_BONDS_2' },
    TECH_NODE_THE_RICH_DO_THEIR_PART_1 = { 'TECH_NODE_LUXURY_PROPAGANDA_2' },
    TECH_NODE_TIMED_EXPLOSIVE_SHELLS_1 = { 'TECH_NODE_MOBILE_ARTILLERY_1' },
    TECH_NODE_TRANSPORTABLE_EXPLOSIVES_1 = { 'TECH_NODE_RIFLEMAN_KIT_1' },
    TECH_NODE_TRANSPORTABLE_EXPLOSIVES_2 = { 'TECH_NODE_TRANSPORTABLE_EXPLOSIVES_1' },
    TECH_NODE_TRANSPORTABLE_EXPLOSIVES_3 = { 'TECH_NODE_TRANSPORTABLE_EXPLOSIVES_2' },
    TECH_NODE_TREAD_ADVANCES_1 = { 'TECH_NODE_MECHANIC_TEAM_3', 'TECH_NODE_MECHANIZED_WARFARE_3' },
    TECH_NODE_TRENCH_ENGINEERING_2 = { 'TECH_NODE_TRENCH_ENGINEERING_1' },
    TECH_NODE_VICTORY_IN_DEFEAT_1 = { 'TECH_NODE_RECRUITMENT_DRIVE_3' },
}

local function assert_valid_research_order(name, order)
    confirm(type(order) == 'table', name .. ': order table missing')
    local expected_n = 0
    for _ in pairs(TECH_PREREQS) do
        expected_n = expected_n + 1
    end
    confirm(#order == expected_n, name .. ': expected ' .. expected_n .. ' techs, got ' .. #order)
    local unlocked = {}
    local pos = {}
    for i = 1, #order do
        local node = order[i]
        confirm(TECH_PREREQS[node] ~= nil, name .. ': unknown tech ' .. tostring(node))
        confirm(not unlocked[node], name .. ': duplicate tech ' .. tostring(node))
        local reqs = TECH_PREREQS[node]
        for j = 1, #reqs do
            confirm(
                unlocked[reqs[j]] == true,
                name .. ': prereq inversion at #' .. i .. ' ' .. node .. ' needs ' .. reqs[j]
            )
        end
        unlocked[node] = true
        pos[node] = i
    end
    confirm(pos.TECH_NODE_TAXATION_AND_BONDS_1 ~= nil and pos.TECH_NODE_TAXATION_AND_BONDS_1 <= 20)
    confirm(pos.TECH_NODE_TAXATION_AND_BONDS_2 ~= nil and pos.TECH_NODE_TAXATION_AND_BONDS_2 <= 25)
    confirm(pos.TECH_NODE_TAXATION_AND_BONDS_3 ~= nil and pos.TECH_NODE_TAXATION_AND_BONDS_3 <= 30)
    confirm(pos.TECH_NODE_INTELLIGENCE_WARFARE_1 ~= nil)
end

local function test_research_orders_and_process_tech_tree()
    local orders = StratRule.build_all_research_orders(StratData)
    local expected_keys = {
        'Balanced_1914_Allied',
        'Balanced_1914_German',
        'Balanced_1916_Allied',
        'Balanced_1916_German',
        'Balanced_1918_German',
    }
    for i = 1, #expected_keys do
        assert_valid_research_order(expected_keys[i], orders[expected_keys[i]])
    end

    -- Verify campaign_num + faction_type mapping across all starts and both nations.
    local cases = {
        { cn = 1, fac = 11, key = 'Balanced_1914_Allied' },
        { cn = 2, fac = 12, key = 'Balanced_1914_German' },
        { cn = 3, fac = 11, key = 'Balanced_1916_Allied' },
        { cn = 4, fac = 12, key = 'Balanced_1916_German' },
        { cn = 5, fac = 12, key = 'Balanced_1918_German' },
        { cn = 6, fac = 11, key = 'Balanced_1918_German' },
    }
    for i = 1, #cases do
        local c = cases[i]
        confirm(StratRule.select_research_order_key(c.cn, c.fac) == c.key)
        local env, state = make_strat_env({ campaign_num = c.cn, faction_type = c.fac })
        env.InitializeAI(2, c.fac)
        env.TGWStrategicAI:ProcessTechTree()
        confirm(state.stock_process_tech_calls == 1)
        assert_valid_research_order(c.key .. '_live', env.TGWStrategicAI.TechTreeBuildOrder)
        confirm(env.TGWStrategicAI.TechTreeBuildOrder[1] == orders[c.key][1])
        -- No free tech cheats re-enabled even on CampaignNumber == 6 when free_tech is off.
        confirm(env.TGWStrategicAI.EnforcedTechProgression == false)
    end

    -- Old-save reload: ProcessTechTree installs corrected order with zero state schema changes.
    local env_old = make_strat_env({ campaign_num = 2, faction_type = 12 })
    env_old.InitializeAI(2, 12)
    local saved_plain = Util.copy(env_old.V2_BestAI_StratState)
    local env_reloaded = make_strat_env({ campaign_num = 2, faction_type = 12 })
    env_reloaded.V2_BestAI_StratState = saved_plain
    env_reloaded.TGWStrategicAI:ProcessTechTree()
    assert_valid_research_order('reloaded_1914_german', env_reloaded.TGWStrategicAI.TechTreeBuildOrder)
end

local function simulate_research_start(order, init_owned)
    local owned = {}
    for k in pairs(init_owned) do
        owned[k] = true
    end
    local rp = 2
    for _ = 1, 20 do
        rp = rp + 2
        for i = 1, #order do
            local node = order[i]
            if not owned[node] then
                local reqs = TECH_PREREQS[node]
                for j = 1, #reqs do
                    confirm(owned[reqs[j]] == true, 'blocked prereq in turn sim: ' .. node)
                end
                if rp < 2 then
                    break
                end
                rp = rp - 2
                owned[node] = true
            end
        end
    end
    confirm(
        owned.TECH_NODE_TAXATION_AND_BONDS_1
            and owned.TECH_NODE_TAXATION_AND_BONDS_2
            and owned.TECH_NODE_TAXATION_AND_BONDS_3,
        'all three Taxation & Bonds techs must unlock without free tech'
    )
end

local function test_research_turn_simulation()
    local orders = StratRule.build_all_research_orders(StratData)
    local sim_starts = {
        { cn = 1, fac = 11, init = { TECH_NODE_INTELLIGENCE_WARFARE_1 = true } },
        { cn = 2, fac = 12, init = { TECH_NODE_MOBILE_ARTILLERY_1 = true } },
        {
            cn = 3,
            fac = 11,
            init = { TECH_NODE_STORAGE_AND_PRESERVATION_1 = true, TECH_NODE_TAXATION_AND_BONDS_1 = true },
        },
        {
            cn = 4,
            fac = 12,
            init = { TECH_NODE_STORAGE_AND_PRESERVATION_1 = true, TECH_NODE_TAXATION_AND_BONDS_1 = true },
        },
    }
    for i = 1, #sim_starts do
        local st = sim_starts[i]
        simulate_research_start(orders[StratRule.select_research_order_key(st.cn, st.fac)], st.init)
    end
end

test_research_orders_and_process_tech_tree()
test_research_turn_simulation()
print('test_enemy_commander_strategic: PASS')
