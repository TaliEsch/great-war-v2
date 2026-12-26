-- Stage 5 Design-C Trench Siting offline test suite:
-- Verifies zero difficulty scaling, 1914-1918 doctrine depth shifts, Attack vs Defence
-- honest pre-battle Supply caps, displaced +24 Supply bare-ground allowance, Stage 4
-- persona belt/mortar tilts, strict kept-trench & wrong-way capture protection,
-- refusal fallback, multi-seed variety, stock 3-template union fallback, and E1/E2 witness.

local load_fixture, check = dofile('tools/lua/harness.lua')
local extracted_dir = (type(arg[1]) == 'string' and arg[1] ~= '') and arg[1] or nil
local base_lua = extracted_dir or 'mod/Data/luaversions/current/lua/'
local witness_path = extracted_dir and (extracted_dir .. 'AI/V2_TESTAiStage5.lua')
    or 'tools/lua/V2_TESTAiStage5.lua'
local adapter_path = extracted_dir and (extracted_dir .. 'AI/V2_Strategies/V2_AI_TrenchSiting.lua')
    or 'tools/lua/V2_TESTTrenchSiting.lua'
local load_mod, make_env = load_fixture(type(arg[2]) == 'string' and arg[2]:match('.+') or nil)

local function load_siting(rel)
    return load_mod(base_lua .. rel, make_env())
end

local SitingData = load_siting('V2/Mechanics/trench_sitingData.lua')
local Siting = load_siting('V2/Mechanics/trench_siting.lua')
local SitingAdapter = load_mod(adapter_path, make_env())
local Witness5 = load_mod(witness_path, make_env())

local function append_zone_cell(cands, next_id, z, fl, x, xi)
    local v0, v1 = Siting.infer_endpoints(x, z.y, 'FIRING_TRENCH_BASIC_GERMAN', 'TRENCH')
    cands[#cands + 1] = {
        id = 'tr_' .. next_id(),
        cat = 'TRENCH',
        object_type = 'FIRING_TRENCH_BASIC_GERMAN',
        x = x,
        y = z.y,
        facing = 270,
        zone = z.name,
        flank = fl.name,
        v0 = v0,
        v1 = v1,
        is_diag = false,
        elev = z.elev,
        road = (xi == 1) and 0.8 or 0.2,
        flag_score = z.flag,
        wood_edge = 0.1,
    }
    local cx, cy = x - 960, z.y + 800
    local cv0, cv1 = Siting.infer_endpoints(cx, cy, 'COMMUNICATION_TRENCH_01', 'COMM')
    cands[#cands + 1] = {
        id = 'cm_' .. next_id(),
        cat = 'COMM',
        object_type = 'COMMUNICATION_TRENCH_01',
        x = cx,
        y = cy,
        facing = 329,
        zone = z.name,
        flank = fl.name,
        v0 = v0,
        v1 = cv1 or cv0,
        spine_val = 0.7,
        flag_score = z.flag,
    }
    cands[#cands + 1] = {
        id = 'sp_' .. next_id(),
        cat = 'SPUR',
        object_type = 'TRENCH_SPUR_MG_GERMAN',
        mortar_type = 'TRENCH_SPUR_MORTAR_GERMAN',
        x = x + 960,
        y = z.y - 350,
        facing = 270,
        zone = z.name,
        flank = fl.name,
        anchor_v = v1,
        elev = z.elev,
        road = 0.6,
        flag_score = z.flag,
    }
    cands[#cands + 1] = {
        id = 'wr_' .. next_id(),
        cat = 'WIRE',
        object_type = 'GRID_PLACE_BARBWIRE',
        x = x,
        y = z.y - 1200,
        facing = 270,
        zone = z.name,
        flank = fl.name,
        road = 0.5,
        flag_score = z.flag,
    }
end

local function make_lattice_pool()
    local cands, id = {}, 0
    local function next_id()
        id = id + 1
        return id
    end
    local zones = {
        { name = 'front', y = 2020, elev = 0.6, flag = 0.8 },
        { name = 'support', y = 4420, elev = 0.8, flag = 0.5 },
        { name = 'reserve', y = 6820, elev = 0.7, flag = 0.3 },
        { name = 'hq', y = 9220, elev = 0.9, flag = 0.2 },
    }
    local flanks = {
        { name = 'west', xs = { -7660, -5740, -3820, -1900 } },
        { name = 'center', xs = { 20, 1940, 3860 } },
        { name = 'east', xs = { 5780, 7700, 9620 } },
    }
    for zi = 1, #zones do
        for fi = 1, #flanks do
            local fl = flanks[fi]
            for xi = 1, #fl.xs do
                append_zone_cell(cands, next_id, zones[zi], fl, fl.xs[xi], xi)
            end
        end
    end
    for i = 1, 5 do
        cands[#cands + 1] = {
            id = 'ar_' .. next_id(),
            cat = 'ARTY',
            object_type = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00',
            x = -5000 + (i - 1) * 2600,
            y = 11220,
            facing = 270,
            zone = 'hq',
            flank = 'center',
            rear_safety = 0.9,
            road = 0.4,
        }
    end
    cands[#cands + 1] = {
        id = 'bl_' .. next_id(),
        cat = 'BALLOON',
        object_type = 'TRENCH_SPUR_OBS_BALLOON_GERMAN',
        x = 20,
        y = 11800,
        facing = 270,
        zone = 'hq',
        flank = 'center',
        rear_safety = 0.95,
        elev = 0.8,
    }
    return cands
end

local function mock_price(obj_type)
    local cat = Siting.classify_existing(obj_type)
    if cat == 'WIRE' then
        return SitingData.default_prices.GRID_PLACE_BARBWIRE
    end
    if cat == 'SPUR' then
        return SitingData.default_prices.TRENCH_SPUR_MG
    end
    if cat == 'ARTY' then
        local is_light = string.find(obj_type, 'LIGHT', 1, true) ~= nil
        return SitingData.default_prices[is_light and 'TRENCH_ARTILLERY_LIGHT' or 'TRENCH_ARTILLERY_HEAVY']
    end
    if cat == 'BALLOON' then
        return SitingData.default_prices.TRENCH_SPUR_OBS_BALLOON
    end
    return SitingData.default_prices.FIRING_TRENCH_BASIC
end

local function make_engine(opts)
    local o = opts or {}
    local currency = o.supply or 1050
    local refuse_xy = o.refuse_xy or {}
    local existing = o.existing or {}
    local calls = 0
    return {
        get_currency = function()
            return currency
        end,
        get_front_age = function()
            return o.front_age or 2
        end,
        get_campaign_year = function()
            return o.year or 1916
        end,
        is_offensive = function()
            return o.offensive == true
        end,
        is_foggy = function()
            return o.foggy == true
        end,
        has_tech = function()
            return o.mortars == true
        end,
        get_existing_works = function()
            return existing
        end,
        can_build_structure = function()
            return true
        end,
        create_structure = function(_, obj_type, x, y, _)
            calls = calls + 1
            if refuse_xy[Siting.vkey(x, y)] then
                return nil, 'blocked_terrain'
            end
            currency = math.max(0, currency - mock_price(obj_type))
            return { id = calls, x = x, y = y, object_type = obj_type }
        end,
    }
end

local function test_doctrine_depth_displaced_and_personas()
    local d14 = Siting.compute_doctrine({ supply = 1000, year = 1914, front_age = 0 }, SitingData)
    local d16 = Siting.compute_doctrine({ supply = 1000, year = 1916, front_age = 2 }, SitingData)
    local d18 = Siting.compute_doctrine({ supply = 1000, year = 1918, front_age = 6 }, SitingData)
    check(
        d14.belt_shares.front > d16.belt_shares.front and d16.belt_shares.front > d18.belt_shares.front,
        'front drop'
    )
    check(
        d18.belt_shares.reserve > d14.belt_shares.reserve and d18.belt_shares.hq > d14.belt_shares.hq,
        'depth grows'
    )
    check(d16.new_comm_target >= 4 and d16.upgrade_target == 2, 'comm target non-zero and honest upgrade cap')

    local atk = Siting.compute_doctrine({ supply = 1000, offensive = true }, SitingData)
    local def = Siting.compute_doctrine({ supply = 1000, offensive = false }, SitingData)
    check(atk.prebattle_budget < def.prebattle_budget and def.prebattle_budget <= 500, 'honest prebattle caps')

    local base_def = Siting.compute_doctrine({ supply = 1050, front_age = 2, kept_firing = 0 }, SitingData)
    local disp_def =
        Siting.compute_doctrine({ supply = 1074, front_age = 2, kept_firing = 0, displaced = true }, SitingData)
    check(disp_def.prebattle_budget == base_def.prebattle_budget + 24, 'displaced channels exact +24 Supply')
    check(disp_def.new_firing_target == base_def.new_firing_target + 8, 'displaced +8 firing')
    check(disp_def.new_comm_target == base_def.new_comm_target + 4, 'displaced +4 comm')

    local iron = Siting.compute_doctrine({ supply = 1000, persona_id = 'IRON_BASTION' }, SitingData)
    local elastic =
        Siting.compute_doctrine({ supply = 1000, persona_id = 'ELASTIC_COUNTERPUNCHER' }, SitingData)
    local opp = Siting.compute_doctrine({ supply = 1000, persona_id = 'OPERATIONAL_OPPORTUNIST' }, SitingData)
    local siege = Siting.compute_doctrine({ supply = 1000, persona_id = 'SIEGE_BREAKER' }, SitingData)
    check(iron.belt_shares.front > elastic.belt_shares.front, 'IRON_BASTION heavier front than ELASTIC')
    check(elastic.belt_shares.reserve > iron.belt_shares.reserve, 'ELASTIC deeper reserve than IRON_BASTION')
    check(opp.prebattle_budget < iron.prebattle_budget, 'OPPORTUNIST saves extra live-battle Supply')
    check(siege.mortar_share > elastic.mortar_share, 'SIEGE_BREAKER higher mortar share')
end

local function trench_id_set(built)
    local s = {}
    for i = 1, #built do
        if built[i].cat == 'TRENCH' then
            s[built[i].id] = true
        end
    end
    return s
end

local function jaccard(a, b)
    local inter, uni = 0, 0
    for k in pairs(a) do
        uni = uni + 1
        if b[k] then
            inter = inter + 1
        end
    end
    for k in pairs(b) do
        if not a[k] then
            uni = uni + 1
        end
    end
    return uni > 0 and (inter / uni) or 1
end

local function test_kept_trenches_and_refusal()
    local pool = make_lattice_pool()
    local kept_ok = {
        object_type = 'FIRING_TRENCH_BASIC_GERMAN',
        x = 20,
        y = 2020,
        facing = 270,
        owner = 1,
        zone = 'front',
        flank = 'center',
    }
    local wrong_way = {
        object_type = 'FIRING_TRENCH_BASIC_GERMAN',
        x = 1940,
        y = 2020,
        facing = 90,
        owner = 1,
        zone = 'front',
        flank = 'center',
    }
    local refuse = { [Siting.vkey(-5740, 2020)] = true }
    local eng =
        make_engine({ supply = 1050, existing = { kept_ok, wrong_way }, refuse_xy = refuse, mortars = true })
    local built, stats = Siting.plan_and_build(eng, 1, pool, SitingData, { seed = 42, side = 'NORTH' })
    check(stats.kept_firing == 1, 'wrong-way captured trench excluded from own kept defence count')
    check(
        stats.refused_calls <= 1 and stats.spent <= stats.prebattle_budget,
        'refusal skipped cleanly within budget'
    )
    check(stats.end_supply >= 550, 'keeps >50% live-battle Supply reserve')
    check(stats.by_cat.TRENCH >= 12 and stats.by_cat.COMM >= 4, 'builds coherent firing + comm network')
    check(stats.by_cat.ARTY_HEAVY + stats.by_cat.ARTY_LIGHT >= 2, 'builds artillery within budget')
    for i = 1, #built do
        local b = built[i]
        check(not (b.cat == 'TRENCH' and b.x == 20 and b.y == 2020), 'never double-digs valid kept trench')
        check(not (b.cat == 'TRENCH' and b.x == 1940 and b.y == 2020), 'never double-digs wrong-way trench')
    end
end

local function test_seed_variety()
    local pool = make_lattice_pool()
    local b_a1 = Siting.plan_and_build(make_engine({ supply = 1050 }), 1, pool, SitingData, { seed = 101 })
    local b_a2 = Siting.plan_and_build(make_engine({ supply = 1050 }), 1, pool, SitingData, { seed = 101 })
    local b_b1 = Siting.plan_and_build(make_engine({ supply = 1050 }), 1, pool, SitingData, { seed = 999 })
    check(#b_a1 == #b_a2 and b_a1[1].id == b_a2[1].id, 'deterministic for same seed')
    check(
        jaccard(trench_id_set(b_a1), trench_id_set(b_b1)) < 0.95,
        'different seeds vary selected trench layouts'
    )
end

local function test_stock_template_union_fallback()
    local tpl0 = {
        { ObjectType = 'FIRING_TRENCH_BASIC_GERMAN', Position = { X = 20, Y = 2020 }, Facing = 270 },
        { ObjectType = 'COMMUNICATION_TRENCH_01', Position = { X = -940, Y = 2820 }, Facing = 329 },
    }
    local tpl1 = {
        { ObjectType = 'FIRING_TRENCH_BASIC_GERMAN', Position = { X = 20, Y = 2020 }, Facing = 270 },
        { ObjectType = 'FIRING_TRENCH_BASIC_GERMAN', Position = { X = 1940, Y = 8420 }, Facing = 270 },
    }
    local merged = Siting.merge_template_pool({ tpl0, tpl1 }, 'NORTH')
    check(#merged == 3, 'stock 3-template union deduplicates overlapping entries')
    check(merged[1].v0 ~= nil and merged[1].v1 ~= nil, 'inferred lattice endpoints on fallback pool')
    check(merged[1].zone == 'front' and merged[3].zone == 'hq', 'inferred front vs hq depth bands')
end

local function make_adapter_ctx()
    local state = { supply = 1000 }
    local hq_obj =
        { cls = 'Building', tname = 'COMMAND_TRENCH_GERMAN', x = 20, y = 12420, facing = 270, owner = 1 }
    local ctx = {
        data = { OffensiveMode = false, WeatherIsFoggy = false },
        game = {
            Get_Player_Currency = function()
                return state.supply
            end,
            Collect_Objects_In_Range_Of_Point = function()
                return { hq_obj }
            end,
            Get_Object_Classification = function(o)
                return o.cls
            end,
            Is_Object_In_State = function()
                return false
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
            Get_Object_Facing = function(o)
                return o.facing
            end,
            Get_Object_Owner_Player = function(o)
                return o.owner
            end,
            Can_Player_Build_Structure = function()
                return true
            end,
        },
        server = {
            Get_Current_Front_Age = function()
                return 2
            end,
            Request_Create_Structure = function(_, obj_type, x, y, facing)
                if math.abs(x) > 50000 or (x == -5740 and y == 2020) then
                    return nil
                end
                state.supply = math.max(0, state.supply - 2)
                return { cls = 'Building', tname = obj_type, x = x, y = y, facing = facing, owner = 1 }
            end,
        },
    }
    return ctx
end

local function test_adapter_run_and_witness()
    local attempts = {}
    local ctx = make_adapter_ctx()
    local built, stats = SitingAdapter.run(Siting, SitingData, ctx, 1, make_lattice_pool(), {
        is_candidate_pool = true,
        run_e1_probe = true,
        seed = 77,
        persona_id = 'IRON_BASTION',
        witness = {
            on_structure_attempt = function(ev)
                attempts[#attempts + 1] = ev
            end,
        },
    })
    check(#built >= 12 and stats.refused_calls == 1, 'adapter builds cleanly and records 1 refused legal call')
    check(
        attempts[1].is_e1_probe == true and not attempts[1].accepted,
        'explicit E1 out-of-bounds probe refused'
    )
    check(attempts[1].before_supply == attempts[1].after_supply, 'E1 probe charges 0 Supply on refusal')

    local seen = {}
    local w5 = Witness5.create(function(name)
        seen[name] = true
        return true
    end)
    w5.on_siting_start(true)
    for i = 1, #attempts do
        w5.on_structure_attempt(attempts[i])
    end
    w5.on_siting_done(stats)
    check(seen['AI.V2_TEST5_siting_init'] and seen['AI.V2_TEST5_siting_no_sup_ok'], 'init + no sup')
    check(seen['AI.V2_TEST5_siting_e1_zero_cost'] and seen['AI.V2_TEST5_siting_e2_no_snap_ok'], 'E1 + E2 ok')
    check(seen['AI.V2_TEST5_siting_accept_90_ok'] and seen['AI.V2_TEST5_siting_comm_ok'], '90% accept + comm')
    check(seen['AI.V2_TEST5_siting_done'] and not seen['AI.V2_TEST5_siting_snap_fault'], 'done + 0 snap faults')
    check(not seen['AI.V2_TEST5_siting_e1_cost_fault'], '0 cost faults')
end

local function test_witness_faults_and_low_acceptance()
    local faults = {}
    local wf = Witness5.create(function(name)
        faults[name] = true
        return true
    end)
    wf.on_structure_attempt({ accepted = false, is_e1_probe = true, before_supply = 100, after_supply = 98 })
    wf.on_structure_attempt({ accepted = true, req_x = 20, req_y = 2020, created_x = 500, created_y = 2020 })
    wf.on_structure_attempt({ accepted = false, before_supply = 98, after_supply = 98 })
    wf.on_siting_done({ by_cat = { COMM = 2 } })
    check(faults['AI.V2_TEST5_siting_e1_cost_fault'] == true, 'detects E1 refusal cost fault')
    check(faults['AI.V2_TEST5_siting_snap_fault'] == true, 'detects E2 silent snap fault')
    check(faults['AI.V2_TEST5_siting_accept_90_ok'] == nil, '50% legal acceptance does NOT emit accept_90_ok')
    check(faults['AI.V2_TEST5_siting_e2_no_snap_ok'] == nil, 'snap prevents e2_no_snap_ok')
end

local function make_stock_layout()
    local layout = {}
    local ys = { 2020, 4420, 6820, 9220 }
    local xs = { -5740, -3820, -1900, 20, 1940, 3860 }
    for yi = 1, #ys do
        for xi = 1, #xs do
            local x, y = xs[xi], ys[yi]
            layout[#layout + 1] = {
                ObjectType = 'FIRING_TRENCH_BASIC_GERMAN',
                Position = { X = x, Y = y },
                Facing = 270,
            }
            layout[#layout + 1] = {
                ObjectType = 'COMMUNICATION_TRENCH_01',
                Position = { X = x - 720, Y = y + 400 },
                Facing = 329,
            }
            layout[#layout + 1] = {
                ObjectType = 'GRID_PLACE_BARBWIRE',
                Position = { X = x, Y = y - 1200 },
                Facing = 270,
            }
        end
    end
    return layout
end

local function make_wrapper_require(env, receipts)
    return function(modname)
        if modname == 'AI.TGWAI' then
            return true
        end
        if string.sub(modname, 1, 12) == 'AI.V2_TEST5_' then
            receipts[modname] = true
            if extracted_dir then
                return load_mod(extracted_dir .. modname:gsub('%.', '/') .. '.lua', env)
            end
            return true
        end
        if modname == 'AI.V2_TESTAiStage5' then
            return load_mod(witness_path, make_env())
        end
        if modname == 'AI.V2_Strategies.V2_AI_TrenchSiting' then
            return load_mod(adapter_path, make_env())
        end
        return load_mod(base_lua .. modname:gsub('%.', '/') .. '.lua', make_env())
    end
end

local function make_wrapper_env()
    local env = make_env()
    local base_ctx = make_adapter_ctx()
    local state = { supply = 1000, orig_calls = 0, created = 0, receipts = {}, orig_pt = nil }
    env.AIData = {
        AIPlayer = 1,
        OffensiveMode = false,
        WeatherIsFoggy = false,
        Currency_CampaignMinimumSupplement = 200,
        Currency_SpurPurchaseMinimumSupplement = 100,
        Currency_TrenchPurchaseMinimumSupplement = 100,
        Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50,
    }
    env.InitializeAI = function() end
    env.LoadGameplayData = function(_)
        env.AIData.Currency_CampaignMinimumSupplement = 200
        env.AIData.Currency_SpurPurchaseMinimumSupplement = 100
        env.AIData.Currency_TrenchPurchaseMinimumSupplement = 100
        env.AIData.Currency_CommunicationsTrenchPurchaseMinimumSupplement = 50
    end
    local orig_pt = function(_, _, _, _)
        state.orig_calls = state.orig_calls + 1
        return 42
    end
    state.orig_pt = orig_pt
    env.PreBattleManager = {
        PurchaseTrenches = orig_pt,
        Supplement = function()
            return 99
        end,
    }
    env.OffenseManager = {
        Init = function() end,
        Director = function() end,
        ScoutCheck = function() end,
        CoordinateAttackers = function() end,
    }
    env.DefenseManager = { AllocateDefenses = function() end, AllocateTrenches = function() end }
    env.AbilityManager = { LaunchAirMission = function() end, RequestArtillery = function() end }
    env.Misc = {
        GetObjectsInRadius = function()
            return {}
        end,
        IsObjectValid = function()
            return true
        end,
    }
    env.PGGame = base_ctx.game
    env.PGGame.Get_Is_Campaign = function()
        return false
    end
    env.PGGame.Get_Player_Currency = function()
        return state.supply
    end
    env.PGGame.Is_Timer_Active = function()
        return false
    end
    env.PGGame.Stop_Timer = function() end
    env.PGServer = base_ctx.server
    env.PGServer.Get_Current_Front_Battle_Count = function()
        return 0
    end
    env.PGServer.Request_Create_Structure = function(_, obj_type, x, y, facing)
        if math.abs(x) > 50000 then
            return nil
        end
        state.supply = math.max(0, state.supply - 2)
        state.created = state.created + 1
        return { cls = 'Building', tname = obj_type, x = x, y = y, facing = facing, owner = 1 }
    end
    env.require = make_wrapper_require(env, state.receipts)
    return env, state
end

local function assert_stage5_receipts(receipts)
    local required = {
        'AI.V2_TEST5_siting_init',
        'AI.V2_TEST5_siting_no_sup_ok',
        'AI.V2_TEST5_siting_e1_zero_cost',
        'AI.V2_TEST5_siting_e2_no_snap_ok',
        'AI.V2_TEST5_siting_accept_90_ok',
        'AI.V2_TEST5_siting_comm_ok',
        'AI.V2_TEST5_siting_done',
    }
    for i = 1, #required do
        check(receipts[required[i]] == true, 'missing receipt ' .. required[i])
    end
    check(not receipts['AI.V2_TEST5_siting_sup_fault'], 'no sup fault')
    check(not receipts['AI.V2_TEST5_siting_e1_cost_fault'], 'no E1 cost fault')
    check(not receipts['AI.V2_TEST5_siting_snap_fault'], 'no E2 snap fault')
end

local function test_wrapper_trench_siting_wiring()
    local layout = make_stock_layout()
    if not extracted_dir then
        local env0, st0 = make_wrapper_env()
        load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env0)
        env0.LoadGameplayData('AI.data.DefaultData')
        check(
            env0.PreBattleManager:PurchaseTrenches(1, 1000, layout) == 42,
            'unattached uses stock Fortify path'
        )
        check(st0.orig_calls == 1 and st0.created == 0, 'normal build untouched without opt-in attach')
        check(env0.V2_BestAI_AttachTrenchSiting(nil) == false, 'invalid attach returns false')
    end

    local env, st = make_wrapper_env()
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    if not extracted_dir then
        local ok_attach = env.V2_BestAI_AttachTrenchSiting(
            SitingData,
            Siting,
            SitingAdapter,
            Witness5.create(env.require),
            { run_e1_probe = true }
        )
        check(ok_attach == true, 'opt-in attach succeeds')
    end
    env.LoadGameplayData('AI.data.DefaultData')
    local spent = env.PreBattleManager:PurchaseTrenches(1, 1000, layout)
    check(st.orig_calls == 0, 'Design C handles PurchaseTrenches without stock fallback')
    check(type(spent) == 'number' and spent > 0 and spent == 1000 - st.supply, 'spent matches Supply delta')
    check(st.created >= 12, 'Design C built firing + comm works through wrapper')
    local root = env.V2_BestAI_StoreRoot()
    check(type(root) == 'table' and root.slots.general_personas.data.persona_id ~= nil, 'persona slot active')
    assert_stage5_receipts(st.receipts)

    local env_err, st_err = make_wrapper_env()
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env_err)
    local broken = {
        run = function()
            error('siting_boom')
        end,
    }
    check(env_err.V2_BestAI_AttachTrenchSiting(SitingData, Siting, broken, nil, {}) == true, 'attach broken')
    env_err.LoadGameplayData('AI.data.DefaultData')
    local fb = env_err.PreBattleManager:PurchaseTrenches(1, 1000, layout)
    check(fb == 42 and st_err.orig_calls == 1, 'siting error falls back to stock PurchaseTrenches')
    check(env_err.V2_BestAI_State.disabled == true, 'siting error triggers V2_BestAI_Rollback')
    check(
        env_err.PreBattleManager.PurchaseTrenches == st_err.orig_pt,
        'rollback restores stock PurchaseTrenches'
    )
end

test_doctrine_depth_displaced_and_personas()
test_kept_trenches_and_refusal()
test_seed_variety()
test_stock_template_union_fallback()
test_adapter_run_and_witness()
test_witness_faults_and_low_acceptance()
test_wrapper_trench_siting_wiring()
print('test_trench_siting: PASS')
