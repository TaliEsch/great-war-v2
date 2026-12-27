-- Stage 5 Design-C Trench Siting offline test suite:
-- Verifies V2/Core + V2/Store reducer contract & reload round-trip, verified build-17044257
-- CObjectSet / TACTICALPRICE / Get_Campaign_Date_Year / weather / HQ / faction APIs,
-- PreBattleManager:GetBaseObjectType normalization, AIData.Assets + MySpurs population,
-- 1914-1918 doctrine depth shifts, Attack vs Defence honest Supply caps, displaced +24 Supply
-- allowance, Stage 4 persona tilts, kept-trench & wrong-way capture protection, refusal
-- fallback, multi-seed variety, fail-closed E1/E2 witness, and clamped fallback Supply.

local load_fixture, check = dofile('tools/lua/harness.lua')
local extracted_dir = (type(arg[1]) == 'string' and arg[1] ~= '') and arg[1] or nil
local is_front = arg[3] == 'front'
local base_lua = extracted_dir or 'mod/Data/luaversions/current/lua/'
local witness_path = (extracted_dir and not is_front) and (extracted_dir .. 'AI/V2_TESTAiStage5.lua')
    or 'tools/lua/V2_TESTAiStage5.lua'
local adapter_path = base_lua .. 'AI/V2_Strategies/V2_AI_TrenchSiting.lua'
local load_mod, make_env = load_fixture(type(arg[2]) == 'string' and arg[2]:match('.+') or nil)

local function load_siting(rel)
    return load_mod(base_lua .. rel, make_env())
end

local Core = load_siting('V2/Core.lua')
local Store = load_siting('V2/Store.lua')
local Util = load_siting('V2/Util.lua')
local SitingData = load_siting('V2/Mechanics/trench_sitingData.lua')
local Siting = load_siting('V2/Mechanics/trench_siting.lua')
local SitingAdapter = load_mod(adapter_path, make_env())
local Witness5 = load_mod(witness_path, make_env())

local function make_object_set_api(existing_list)
    return {
        Create_ObjectSet = function()
            return { items = {} }
        end,
        Collect_Objects_In_Range_Of_Point = function(set)
            check(type(set) == 'table' and type(set.items) == 'table', 'CObjectSet passed as arg 1')
            for i = 1, #existing_list do
                set.items[#set.items + 1] = existing_list[i]
            end
            return nil
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set.items[i]
            end
        end,
    }
end

local function cell_faction_spec(is_allies)
    if is_allies then
        return {
            mg = 'TRENCH_SPUR_MG_VICKERS_03',
            mortar = 'TRENCH_SPUR_MORTAR_STOKES_03',
            facing = 90,
            dir = 1,
        }
    end
    return {
        mg = 'TRENCH_SPUR_MG_GERMAN',
        mortar = 'TRENCH_SPUR_MORTAR_GERMAN',
        facing = 270,
        dir = -1,
    }
end

local function append_zone_cell(cands, next_id, z, fl, x, xi, spec)
    local v0, v1 = Siting.infer_endpoints(x, z.y, 'FIRING_TRENCH_BASIC', 'TRENCH')
    local rd = (xi == 1) and 0.8 or 0.2
    cands[#cands + 1] = {
        id = 'tr_' .. next_id(),
        cat = 'TRENCH',
        object_type = 'FIRING_TRENCH_BASIC',
        x = x,
        y = z.y,
        facing = spec.facing,
        zone = z.name,
        flank = fl.name,
        v0 = v0,
        v1 = v1,
        is_diag = false,
        elev = z.elev,
        road = rd,
        flag_score = z.flag,
        wood_edge = 0.1,
    }
    local cx, cy = x - 960, z.y - spec.dir * 800
    local cv0, cv1 = Siting.infer_endpoints(cx, cy, 'COMMUNICATION_TRENCH_TRIANGLE_TEST_01', 'COMM')
    cands[#cands + 1] = {
        id = 'cm_' .. next_id(),
        cat = 'COMM',
        object_type = 'COMMUNICATION_TRENCH_TRIANGLE_TEST_01',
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
        object_type = spec.mg,
        mortar_type = spec.mortar,
        x = x + 960,
        y = z.y + spec.dir * 350,
        facing = spec.facing,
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
        y = z.y + spec.dir * 1200,
        facing = spec.facing,
        zone = z.name,
        flank = fl.name,
        road = 0.5,
        flag_score = z.flag,
    }
end

local function make_lattice_pool(is_allies)
    local cands, id = {}, 0
    local function next_id()
        id = id + 1
        return id
    end
    local sign = is_allies and -1 or 1
    local spec = cell_faction_spec(is_allies)
    local zones = {
        { name = 'front', y = sign * 2020, elev = 0.6, flag = 0.8 },
        { name = 'support', y = sign * 4420, elev = 0.8, flag = 0.5 },
        { name = 'reserve', y = sign * 6820, elev = 0.7, flag = 0.3 },
        { name = 'hq', y = sign * 9220, elev = 0.9, flag = 0.2 },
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
                append_zone_cell(cands, next_id, zones[zi], fl, fl.xs[xi], xi, spec)
            end
        end
    end
    local arty_t = is_allies and 'TRENCH_ARTILLERY_COMPANY_BRITISH_00' or 'TRENCH_ARTILLERY_COMPANY_GERMAN_00'
    for i = 1, 5 do
        cands[#cands + 1] = {
            id = 'ar_' .. next_id(),
            cat = 'ARTY',
            object_type = arty_t,
            x = -5000 + (i - 1) * 2600,
            y = sign * 11220,
            facing = is_allies and 90 or 270,
            zone = 'hq',
            flank = 'center',
            rear_safety = 0.9,
            road = 0.4,
        }
    end
    cands[#cands + 1] = {
        id = 'bl_' .. next_id(),
        cat = 'BALLOON',
        object_type = is_allies and 'TRENCH_SPUR_OBS_BALLOON_ALLIES' or 'TRENCH_SPUR_OBS_BALLOON_CP',
        x = 20,
        y = sign * 11800,
        facing = is_allies and 90 or 270,
        zone = 'hq',
        flank = 'center',
        rear_safety = 0.95,
        elev = 0.8,
    }
    return cands
end

local function mock_tactical_price(obj_type)
    local cat = Siting.classify_existing(obj_type)
    if cat == 'WIRE' then
        return SitingData.default_prices.GRID_PLACE_BARBWIRE
    end
    if cat == 'SPUR' then
        return SitingData.default_prices.TRENCH_SPUR_MG
    end
    if cat == 'ARTY' then
        local u = string.upper(obj_type)
        local is_light = string.find(u, 'LIGHT', 1, true) ~= nil or string.find(u, 'FRENCH_75', 1, true) ~= nil
        return SitingData.default_prices[is_light and 'TRENCH_ARTILLERY_LIGHT' or 'TRENCH_ARTILLERY_HEAVY']
    end
    if cat == 'BALLOON' then
        return SitingData.default_prices.TRENCH_SPUR_OBS_BALLOON
    end
    return SitingData.default_prices.FIRING_TRENCH_BASIC
end

local function make_adapter_ctx(opts)
    local o = opts or {}
    local is_allies = o.faction == 'Faction1'
    local state = { supply = o.supply or 1050, created = {} }
    local hq_name = is_allies and 'STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT'
        or 'STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT'
    local existing = {}
    existing[1] = {
        cls = 'Building',
        tname = hq_name,
        x = 20,
        y = is_allies and -12420 or 12420,
        facing = is_allies and 90 or 270,
        owner = 1,
    }
    if type(o.existing) == 'table' then
        for i = 1, #o.existing do
            existing[#existing + 1] = o.existing[i]
        end
    end
    local set_api = make_object_set_api(existing)
    local refuse_xy = o.refuse_xy or {}
    local function spawn_asset(_, _, asset)
        if type(asset) ~= 'table' or type(asset.Position) ~= 'table' then
            return nil, 'invalid asset', 0
        end
        local x, y = asset.Position.X, asset.Position.Y
        if math.abs(x) > 50000 or refuse_xy[Siting.vkey(x, y)] then
            return nil, 'blocked', 0
        end
        state.supply = math.max(0, state.supply - mock_tactical_price(asset.ObjectType))
        local obj = {
            cls = 'Building',
            tname = asset.ObjectType,
            x = x,
            y = y,
            facing = asset.Facing,
            owner = 1,
        }
        state.created[#state.created + 1] = obj
        return obj, nil, 0
    end
    local pbm = {}
    if type(o.pbm) == 'table' then
        for k, v in pairs(o.pbm) do
            pbm[k] = v
        end
    end
    if pbm.SpawnAsset == nil then
        pbm.SpawnAsset = spawn_asset
    end
    local ctx = {
        core = Core,
        store = Store,
        util = Util,
        data = { OffensiveMode = o.offensive == true },
        pbm = pbm,
        game = {
            Get_Player_Currency = function()
                return state.supply
            end,
            Get_Player_Faction = function()
                return o.faction or 'Faction2'
            end,
            Get_Campaign_Date_Year = function()
                return o.year or 1916
            end,
            Get_Default_Attribute_Value = function(obj_type, attr, level)
                check(level == nil or level == 0, 'Get_Default_Attribute_Value level must be nil or 0')
                if attr == 'TACTICALPRICE' then
                    return mock_tactical_price(obj_type)
                end
                return 0
            end,
            Create_ObjectSet = set_api.Create_ObjectSet,
            Collect_Objects_In_Range_Of_Point = set_api.Collect_Objects_In_Range_Of_Point,
            ObjectSet_Values = set_api.ObjectSet_Values,
            Get_Object_Classification = function(obj)
                return obj.cls
            end,
            Is_Object_In_State = function(_, st_name)
                if st_name == 'TECH_TWAR_IndirectWeapon_1' then
                    return o.mortars == true
                end
                if st_name == 'TacticalFOWRevealRangeDecrease' then
                    return o.foggy == true
                end
                return false
            end,
            Get_Object_Type_Name = function(obj)
                return obj.tname
            end,
            Get_Object_X = function(obj)
                return obj.x
            end,
            Get_Object_Y = function(obj)
                return obj.y
            end,
            Get_Object_Facing = function(obj)
                return obj.facing
            end,
            Get_Object_Owner_Player = function(obj)
                return obj.owner
            end,
            Can_Player_Build_Structure = function(_, obj_type)
                if
                    o.block_mortars and string.find(string.upper(tostring(obj_type or '')), 'MORTAR', 1, true)
                then
                    return false
                end
                return true
            end,
        },
        server = {
            Get_Current_Front_Age = function()
                return o.front_age or 2
            end,
        },
    }
    return ctx, state
end

local function test_hq_matching_and_doctrine()
    check(Siting.is_hq_type('TRENCH_HQ_TRIANGLE') == true, 'matches TRENCH_HQ_TRIANGLE')
    check(Siting.is_hq_type('STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT') == true, 'matches Allied HQ')
    check(Siting.is_hq_type('STRUCTURE_FACTION2_HQ_03_SPAWN_OBJECT') == true, 'matches CP HQ')
    check(Siting.classify_existing('TRENCH_HQ_TRIANGLE') == 'HQ', 'classifies TRENCH_HQ_TRIANGLE as HQ')
    check(Siting.classify_existing('COMMAND_TRENCH_GERMAN') ~= 'HQ', 'does not match fabricated COMMAND string')
    check(SitingData.max_trench_upgrades == nil, 'dead upgrade fields removed')
    check(SitingData.default_prices.TRENCH_RESERVE_BUNKER == nil, 'dead bunker price removed')

    local d14 = Siting.compute_doctrine({ supply = 1000, year = 1914, front_age = 0 }, SitingData)
    local d16 = Siting.compute_doctrine({ supply = 1000, year = 1916, front_age = 2 }, SitingData)
    local d18 = Siting.compute_doctrine({ supply = 1000, year = 1918, front_age = 6 }, SitingData)
    check(
        d14.belt_shares.front > d16.belt_shares.front and d16.belt_shares.front > d18.belt_shares.front,
        'front drop across 1914-1918'
    )
    check(
        d18.belt_shares.reserve > d14.belt_shares.reserve and d18.belt_shares.hq > d14.belt_shares.hq,
        'depth grows across 1914-1918'
    )
    check(
        d16.new_comm_target >= 4 and d16.upgrade_target == nil,
        'comm target non-zero, no dead upgrade_target'
    )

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

local function test_core_store_contract_and_reload()
    local noop = function() end
    local runtime = {
        config = {
            schema = 3,
            log_prefix = 'V2 test_siting ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 2,
            max_round = 100,
        },
        core = Core,
        store = Store,
        util = Util,
        log = { result = noop, candidate = noop, ignored = noop, event = noop },
        modules = { { rule = Siting, data = SitingData } },
    }
    local root = Store.start(runtime, 0, nil, false)
    check(Siting.id == 'trench_siting' and Siting.version == 1, 'V2/Core rule metadata')
    check(root.slots.trench_siting ~= nil and not root.slots.trench_siting.disabled, 'slot initialized')
    local ctx = make_adapter_ctx({ supply = 1050, mortars = true })
    ctx.runtime, ctx.root = runtime, root
    local built, stats, refs = SitingAdapter.run(Siting, SitingData, ctx, 1, make_lattice_pool(false), {
        is_candidate_pool = true,
        seed = 42,
    })
    check(#built >= 12 and stats.by_cat.TRENCH >= 12 and stats.by_cat.COMM >= 4, 'Core-routed siting works')
    check(root.slots.trench_siting.data.phase == 'DONE', 'reducer reached DONE phase')
    check(not root.slots.trench_siting.disabled, 'slot remained valid throughout siting')
    check(#refs.trenches == stats.by_cat.TRENCH, 'returned CObjectRef handles for trenches')
    check(#refs.arty_heavy == stats.by_cat.ARTY_HEAVY, 'returned CObjectRef handles for heavy arty')
    check(#refs.arty_light == stats.by_cat.ARTY_LIGHT, 'returned CObjectRef handles for light arty')
    check(#refs.spurs == stats.by_cat.SPUR + stats.by_cat.BALLOON, 'returned CObjectRef handles for spurs')

    local reloaded = Store.start(runtime, 0, Util.copy(root), true)
    check(reloaded.slots.trench_siting.data.spent == stats.spent, 'Store reload preserves siting slot state')
end

local function test_kept_trenches_refusal_and_factions()
    local kept_ok = {
        cls = 'Building',
        tname = 'FIRING_TRENCH_BASIC',
        x = 20,
        y = 2020,
        facing = 270,
        owner = 1,
    }
    local wrong_way = {
        cls = 'Building',
        tname = 'FIRING_TRENCH_BASIC',
        x = 1940,
        y = 2020,
        facing = 90,
        owner = 1,
    }
    local refuse = { [Siting.vkey(-5740, 2020)] = true }
    local ctx = make_adapter_ctx({
        supply = 1050,
        existing = { kept_ok, wrong_way },
        refuse_xy = refuse,
        mortars = true,
    })
    local built, stats, refs = SitingAdapter.run(Siting, SitingData, ctx, 1, make_lattice_pool(false), {
        is_candidate_pool = true,
        seed = 42,
    })
    check(stats.kept_firing == 1, 'wrong-way captured trench excluded from kept defence count')
    check(stats.refused_calls <= 1 and stats.spent <= stats.prebattle_budget, 'refusal skipped within budget')
    check(stats.end_supply >= 550, 'keeps >50% live-battle Supply reserve')
    check(#refs.trenches == stats.by_cat.TRENCH + 1, 'kept friendly trench included in refs.trenches')
    for i = 1, #built do
        local b = built[i]
        check(not (b.cat == 'TRENCH' and b.x == 20 and b.y == 2020), 'never double-digs valid kept trench')
        check(not (b.cat == 'TRENCH' and b.x == 1940 and b.y == 2020), 'never double-digs wrong-way trench')
    end

    -- Allied AI (Faction1, SOUTH, foggy) gets British heavy, French 75 light, _03 Stokes mortar.
    local ctx_a = make_adapter_ctx({
        faction = 'Faction1',
        supply = 1350,
        mortars = true,
        foggy = true,
    })
    local built_a, stats_a = SitingAdapter.run(Siting, SitingData, ctx_a, 1, make_lattice_pool(true), {
        is_candidate_pool = true,
        seed = 55,
    })
    check(stats_a.by_cat.BALLOON == 0, 'foggy weather state suppresses observation balloon')
    local saw_british, saw_f75, saw_stokes_03 = false, false, false
    for i = 1, #built_a do
        local t = built_a[i].object_type
        if t == 'TRENCH_ARTILLERY_COMPANY_BRITISH_00' then
            saw_british = true
        elseif t == 'TRENCH_ARTILLERY_COMPANY_FRENCH_75_00' then
            saw_f75 = true
        elseif t == 'TRENCH_SPUR_MORTAR_STOKES_03' then
            saw_stokes_03 = true
        end
    end
    check(
        saw_british and saw_f75 and saw_stokes_03,
        'Allied AI builds British heavy, French 75 light, and rotated _03 Stokes mortar'
    )
end

local function test_rotated_mortar_and_voter_denial()
    local rot_tpl = {
        { ObjectType = 'FIRING_TRENCH_BASIC_03', Position = { X = 20, Y = -2020 }, Facing = 90 },
        { ObjectType = 'TRENCH_SPUR_MG_VICKERS_03', Position = { X = 980, Y = -1670 }, Facing = 90 },
    }
    local rot_pool = Siting.merge_template_pool({ rot_tpl }, 'SOUTH', SitingData.faction_types.Faction1)
    check(rot_pool[2].mortar_type == 'TRENCH_SPUR_MORTAR_STOKES_03', 'template preserves _03 mortar suffix')
    check(
        Siting.default_price(SitingData, 'TRENCH_SPUR_MORTAR_STOKES_03', 'SPUR')
            == SitingData.default_prices.TRENCH_SPUR_MORTAR,
        'default_price maps mortar spur to TRENCH_SPUR_MORTAR'
    )

    local ctx_mv = make_adapter_ctx({
        faction = 'Faction1',
        supply = 1050,
        mortars = true,
        block_mortars = true,
    })
    local built_mv = SitingAdapter.run(Siting, SitingData, ctx_mv, 1, make_lattice_pool(true), {
        is_candidate_pool = true,
        seed = 55,
    })
    local built_spurs, built_mortars = 0, 0
    for i = 1, #built_mv do
        if built_mv[i].cat == 'SPUR' then
            built_spurs = built_spurs + 1
            if string.find(built_mv[i].object_type, 'MORTAR', 1, true) then
                built_mortars = built_mortars + 1
            end
        end
    end
    check(built_spurs >= 1 and built_mortars == 0, 'mortar voter denial falls back cleanly to MG spur')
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

local function test_seed_variety_and_template_normalization()
    local pool = make_lattice_pool(false)
    local b_a1 = SitingAdapter.run(
        Siting,
        SitingData,
        make_adapter_ctx({ supply = 1050 }),
        1,
        pool,
        { is_candidate_pool = true, seed = 101 }
    )
    local b_a2 = SitingAdapter.run(
        Siting,
        SitingData,
        make_adapter_ctx({ supply = 1050 }),
        1,
        pool,
        { is_candidate_pool = true, seed = 101 }
    )
    local b_b1 = SitingAdapter.run(
        Siting,
        SitingData,
        make_adapter_ctx({ supply = 1050 }),
        1,
        pool,
        { is_candidate_pool = true, seed = 999 }
    )
    check(#b_a1 == #b_a2 and b_a1[1].id == b_a2[1].id, 'deterministic for same seed')
    check(jaccard(trench_id_set(b_a1), trench_id_set(b_b1)) < 0.95, 'different seeds vary trench layouts')

    local norm_calls = 0
    local pbm = {
        GetBaseObjectType = function(_, asset)
            norm_calls = norm_calls + 1
            if asset.ObjectType == 'FIRING_TRENCH_ADVANCED' then
                return { ObjectType = 'FIRING_TRENCH_BASIC', Position = asset.Position, Facing = asset.Facing }
            end
            return asset
        end,
    }
    local raw_tpl = {
        { ObjectType = 'FIRING_TRENCH_ADVANCED', Position = { X = 20, Y = 2020 }, Facing = 270 },
        {
            ObjectType = 'COMMUNICATION_TRENCH_TRIANGLE_TEST_01',
            Position = { X = -940, Y = 2820 },
            Facing = 329,
        },
        { ObjectType = 'FIRING_TRENCH_BASIC', Position = { X = 20, Y = 2020 }, Facing = 270 },
        { ObjectType = 'FIRING_TRENCH_BASIC', Position = { X = 1940, Y = 8420 }, Facing = 270 },
    }
    local norm = SitingAdapter.normalize_layout(pbm, raw_tpl)
    check(
        norm_calls == 4 and norm[1].ObjectType == 'FIRING_TRENCH_BASIC',
        'GetBaseObjectType downgrades template'
    )
    local merged = Siting.merge_template_pool({ norm }, 'NORTH', SitingData.faction_types.Faction2)
    check(#merged == 3, 'normalized union deduplicates upgraded + basic overlap')
    check(merged[1].v0 ~= nil and merged[1].v1 ~= nil, 'inferred lattice endpoints on fallback pool')
    check(merged[1].zone == 'front' and merged[3].zone == 'hq', 'inferred front vs hq depth bands')
end

local function test_adapter_e1_probe_and_witness_fail_closed()
    local attempts = {}
    local ctx = make_adapter_ctx({ supply = 1000, refuse_xy = { [Siting.vkey(-5740, 2020)] = true } })
    local built, stats = SitingAdapter.run(Siting, SitingData, ctx, 1, make_lattice_pool(false), {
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
    check(attempts[1].is_e1_probe == true and not attempts[1].accepted, 'E1 probe refused')
    check(attempts[1].object_type == 'FIRING_TRENCH_BASIC', 'E1 probe uses valid stock FIRING_TRENCH_BASIC')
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

    -- Fail-closed witness checks: nil coords, facing drift, nil currency on refusal all fault.
    local f_nil_xy = {}
    local wn = Witness5.create(function(name)
        f_nil_xy[name] = true
        return true
    end)
    wn.on_structure_attempt({ accepted = true, req_x = 20, req_y = 2020, req_facing = 270 })
    wn.on_structure_attempt({ accepted = false, is_e1_probe = true, before_supply = nil, after_supply = nil })
    wn.on_siting_done({ by_cat = { COMM = 4 } })
    check(f_nil_xy['AI.V2_TEST5_siting_snap_fault'] == true, 'nil created coords emit snap fault')
    check(f_nil_xy['AI.V2_TEST5_siting_e2_no_snap_ok'] == nil, 'nil coords block e2_no_snap_ok')
    check(f_nil_xy['AI.V2_TEST5_siting_e1_cost_fault'] == true, 'nil currency emits E1 cost fault')
    check(f_nil_xy['AI.V2_TEST5_siting_e1_zero_cost'] == nil, 'nil currency never emits zero_cost')

    local f_face = {}
    local wf = Witness5.create(function(name)
        f_face[name] = true
        return true
    end)
    wf.on_structure_attempt({
        accepted = true,
        req_x = 20,
        req_y = 2020,
        req_facing = 0,
        created_x = 20,
        created_y = 2020,
        created_facing = 359.5,
    })
    check(f_face['AI.V2_TEST5_siting_snap_fault'] == nil, '359.5 vs 0 deg wrap-around within 1 deg')
    wf.on_structure_attempt({
        accepted = true,
        req_x = 20,
        req_y = 2020,
        req_facing = 270,
        created_x = 20,
        created_y = 2020,
        created_facing = 275,
    })
    check(f_face['AI.V2_TEST5_siting_snap_fault'] == true, '5 deg facing drift emits snap fault')
end

local function make_stock_layout()
    local layout = {}
    local ys = { 2020, 4420, 6820, 9220 }
    local xs = { -5740, -3820, -1900, 20, 1940, 3860 }
    for yi = 1, #ys do
        for xi = 1, #xs do
            local x, y = xs[xi], ys[yi]
            layout[#layout + 1] = {
                ObjectType = 'FIRING_TRENCH_ADVANCED',
                Position = { X = x, Y = y },
                Facing = 270,
            }
            layout[#layout + 1] = {
                ObjectType = 'COMMUNICATION_TRENCH_TRIANGLE_TEST_01',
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
    for i = 1, 3 do
        layout[#layout + 1] = {
            ObjectType = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00',
            Position = { X = -3000 + (i - 1) * 3000, Y = 11220 },
            Facing = 270,
        }
        layout[#layout + 1] = {
            ObjectType = 'TRENCH_SPUR_MG_GERMAN',
            Position = { X = -2500 + (i - 1) * 2500, Y = 4420 },
            Facing = 270,
        }
    end
    return layout
end

local function make_wrapper_require(env, receipts, omit_siting)
    return function(modname)
        if modname == 'AI.TGWAI' then
            return true
        end
        if
            omit_siting
            and (
                modname == 'V2.Mechanics.trench_siting'
                or modname == 'V2.Mechanics.trench_sitingData'
                or modname == 'AI.V2_Strategies.V2_AI_TrenchSiting'
            )
        then
            error('siting module omitted')
        end
        if string.sub(modname, 1, 12) == 'AI.V2_TEST5_' then
            receipts[modname] = true
            if extracted_dir and not is_front then
                return load_mod(extracted_dir .. modname:gsub('%.', '/') .. '.lua', env)
            end
            return true
        end
        if modname == 'AI.V2_TESTAiStage5' then
            return load_mod(witness_path, make_env())
        end
        return load_mod(base_lua .. modname:gsub('%.', '/') .. '.lua', make_env())
    end
end

local function make_wrapper_env(omit_siting)
    local env = make_env()
    local base_ctx, bstate = make_adapter_ctx({ supply = 1000 })
    local state = {
        bstate = bstate,
        orig_calls = 0,
        last_fb_supply = nil,
        created = 0,
        receipts = {},
        orig_pt = nil,
        base_calls = 0,
    }
    env.AIData = {
        AIPlayer = 1,
        OffensiveMode = false,
        Assets = { DefensiveTrenches = {}, ARTILLERY_HEAVY = {}, ARTILLERY_LIGHT = {}, SPUR = {} },
        MySpurs = {},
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
    local orig_pt = function(_, _, sup, _)
        state.orig_calls = state.orig_calls + 1
        state.last_fb_supply = sup
        return 42
    end
    state.orig_pt = orig_pt
    local orig_spawn = base_ctx.pbm.SpawnAsset
    env.PreBattleManager = {
        PurchaseTrenches = orig_pt,
        Supplement = function()
            return 99
        end,
        GetBaseObjectType = function(_, asset)
            state.base_calls = state.base_calls + 1
            if asset.ObjectType == 'FIRING_TRENCH_ADVANCED' then
                return { ObjectType = 'FIRING_TRENCH_BASIC', Position = asset.Position, Facing = asset.Facing }
            end
            return asset
        end,
        SpawnAsset = function(pbm_self, player, asset)
            local obj, err, reimb = orig_spawn(pbm_self, player, asset)
            if obj ~= nil then
                state.created = state.created + 1
            end
            return obj, err, reimb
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
    env.PGGame.Is_Timer_Active = function()
        return false
    end
    env.PGGame.Stop_Timer = function() end
    env.PGServer = base_ctx.server
    env.PGServer.Get_Current_Front_Battle_Count = function()
        return 0
    end
    env.require = make_wrapper_require(env, state.receipts, omit_siting)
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
    -- Normal build auto-activates Stage 5 Design-C natively (without V2_BestAI_AttachTrenchSiting or TEST witnesses).
    if not extracted_dir or is_front then
        local env_nat, st_nat = make_wrapper_env(false)
        load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env_nat)
        env_nat.LoadGameplayData('AI.data.DefaultData')
        local nat_spent = env_nat.PreBattleManager:PurchaseTrenches(1, 1000, layout)
        check(st_nat.orig_calls == 0 and st_nat.created >= 12, 'normal build auto-activates Design C')
        check(nat_spent > 0 and nat_spent == 1000 - st_nat.bstate.supply, 'normal build spent matches delta')
        check(next(st_nat.receipts) == nil, 'normal build emits zero TEST receipts')
        check(env_nat.V2_BestAI_AttachTrenchSiting(nil) == false, 'invalid attach returns false')
    end
    -- Kits without Stage 5 modules still fall back cleanly to V2_AI_Fortify.
    if not extracted_dir then
        local env0, st0 = make_wrapper_env(true)
        load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env0)
        env0.LoadGameplayData('AI.data.DefaultData')
        check(
            env0.PreBattleManager:PurchaseTrenches(1, 1000, layout) == 42,
            'absent siting modules fall back to Fortify path'
        )
        check(st0.orig_calls == 1 and st0.created == 0, 'absent siting does not invoke Design C')
    end

    local env, st = make_wrapper_env(false)
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    if not extracted_dir or is_front then
        local ok_attach = env.V2_BestAI_AttachTrenchSiting(
            SitingData,
            Siting,
            SitingAdapter,
            Witness5.create(env.require),
            { run_e1_probe = true }
        )
        check(ok_attach == true, 'opt-in TEST witness attach succeeds')
    end
    env.LoadGameplayData('AI.data.DefaultData')
    local spent = env.PreBattleManager:PurchaseTrenches(1, 1000, layout)
    check(st.orig_calls == 0, 'Design C handles PurchaseTrenches without stock fallback')
    check(st.base_calls == #layout, 'wrapper normalized every stock layout entry via GetBaseObjectType')
    check(type(spent) == 'number' and spent > 0 and spent == 1000 - st.bstate.supply, 'spent matches delta')
    check(st.created >= 12, 'Design C built firing + comm + arty + spur works through wrapper')
    check(#env.AIData.Assets.DefensiveTrenches >= 12, 'populated AIData.Assets.DefensiveTrenches')
    check(#env.AIData.Assets.ARTILLERY_HEAVY >= 1, 'populated AIData.Assets.ARTILLERY_HEAVY')
    check(#env.AIData.Assets.ARTILLERY_LIGHT >= 1, 'populated AIData.Assets.ARTILLERY_LIGHT')
    check(#env.AIData.Assets.SPUR >= 1 and #env.AIData.MySpurs == #env.AIData.Assets.SPUR, 'populated spurs')
    local root = env.V2_BestAI_StoreRoot()
    check(type(root) == 'table' and root.slots.general_personas.data.persona_id ~= nil, 'persona slot active')
    check(root.slots.trench_siting.data.phase == 'DONE', 'V2/Core trench_siting slot populated and DONE')
    assert_stage5_receipts(st.receipts)

    -- Partial spend before error must clamp fallback supply to remaining live currency.
    local env_err, st_err = make_wrapper_env(false)
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env_err)
    local broken = {
        run = function()
            st_err.bstate.supply = 760
            error('siting_boom_after_partial_spend')
        end,
    }
    check(env_err.V2_BestAI_AttachTrenchSiting(SitingData, Siting, broken, nil, {}) == true, 'attach broken')
    env_err.LoadGameplayData('AI.data.DefaultData')
    local fb = env_err.PreBattleManager:PurchaseTrenches(1, 1000, layout)
    check(fb == 42 and st_err.orig_calls == 1, 'siting error falls back to stock PurchaseTrenches')
    check(st_err.last_fb_supply == 760, 'fallback clamps supply to remaining live currency after partial spend')
    check(env_err.V2_BestAI_State.disabled == true, 'siting error triggers V2_BestAI_Rollback')
    check(
        env_err.PreBattleManager.PurchaseTrenches == st_err.orig_pt,
        'rollback restores stock PurchaseTrenches'
    )
end

local function test_wrapper_bypass_and_missing_spawn_asset()
    local layout = make_stock_layout()
    -- Historical Battles and Tutorials must bypass Design C and delegate straight to stock PurchaseTrenches.
    local env_hist, st_hist = make_wrapper_env(false)
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env_hist)
    env_hist.LoadGameplayData('AI.data.DefaultData')
    env_hist.AIData.IsNotHistorical = false
    check(
        env_hist.PreBattleManager:PurchaseTrenches(1, 1000, layout) == 42 and st_hist.orig_calls == 1,
        'historical battle bypasses Design C to stock PurchaseTrenches'
    )
    check(st_hist.created == 0 and env_hist.V2_BestAI_State.disabled == false, 'historical bypass stays clean')
    env_hist.AIData.IsNotHistorical = true
    env_hist.AIData.TutorialActive = true
    check(
        env_hist.PreBattleManager:PurchaseTrenches(1, 1000, layout) == 42 and st_hist.orig_calls == 2,
        'tutorial battle bypasses Design C to stock PurchaseTrenches'
    )

    -- Missing PreBattleManager:SpawnAsset must fail closed into V2_BestAI_Rollback and stock fallback.
    local env_nospawn, st_nospawn = make_wrapper_env(false)
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env_nospawn)
    env_nospawn.LoadGameplayData('AI.data.DefaultData')
    env_nospawn.PreBattleManager.SpawnAsset = nil
    local ns_fb = env_nospawn.PreBattleManager:PurchaseTrenches(1, 1000, layout)
    check(ns_fb == 42 and st_nospawn.orig_calls == 1, 'missing SpawnAsset falls back to stock PurchaseTrenches')
    check(env_nospawn.V2_BestAI_State.disabled == true, 'missing SpawnAsset triggers V2_BestAI_Rollback')
end

local function count_in_circle(list, zx, zy, zr)
    local n = 0
    local r2 = zr * zr
    for i = 1, #list do
        local b = list[i]
        local dx, dy = b.x - zx, b.y - zy
        if (dx * dx + dy * dy) <= r2 then
            n = n + 1
        end
    end
    return n
end

local function test_held_ground_nobuild_zones()
    -- Baseline control run without nobuild_zones places >= 1 work inside zone_cp; with
    -- nobuild_zones (plus NaN/inf inputs that must be ignored), zero works land inside zone_cp
    -- and double_dig_prevented stays 0.
    local layout = make_stock_layout()
    local ctx_base, _ = make_adapter_ctx({ supply = 2400 })
    local built_base, _ = SitingAdapter.run(
        Siting,
        SitingData,
        ctx_base,
        1,
        layout,
        { side = 'NORTH', faction = 'Faction2', seed = 1916 }
    )
    check(#built_base > 0, 'baseline siting builds works without nobuild_zones')
    local anchor = built_base[1]
    local zone_cp =
        { cp = 'CAPTURE_POINT_ALLIED_01_000', owner = 'F2', x = anchor.x, y = anchor.y, radius = 2200 }
    check(
        count_in_circle(built_base, zone_cp.x, zone_cp.y, zone_cp.radius) >= 1,
        'baseline control builds inside zone_cp before exclusion'
    )
    local ctx_raw, st_raw = make_adapter_ctx({ supply = 2400 })
    local nan_val = math.huge - math.huge
    local built_hg, stats_hg = SitingAdapter.run(Siting, SitingData, ctx_raw, 1, layout, {
        side = 'NORTH',
        faction = 'Faction2',
        seed = 1916,
        nobuild_zones = {
            zone_cp,
            { cp = 'NAN_X', owner = 'F2', x = nan_val, y = 0, radius = 2200 },
            { cp = 'INF_R', owner = 'F2', x = 0, y = 0, radius = math.huge },
        },
    })
    check(#built_hg > 0 and #st_raw.created > 0, 'siting still builds outside Held Ground no-build circle')
    check(stats_hg.double_dig_prevented == 0, 'no-build exclusions do not inflate double_dig_prevented')
    check(
        count_in_circle(built_hg, zone_cp.x, zone_cp.y, zone_cp.radius) == 0,
        'built works strictly outside Held Ground zone'
    )
end

local function test_held_ground_context_receiver()
    -- Live V2_BestAI_Tactical wrapper: V2_SetHeldGroundContext validates (rejecting <=0, NaN, inf),
    -- defensively copies, forwards zones to PurchaseTrenches, stays volatile, and clears on nil/rollback.
    local layout = make_stock_layout()
    local env, st = make_wrapper_env(false)
    load_mod(base_lua .. 'AI/V2_BestAI_Tactical.lua', env)
    check(env.V2_BestAI_GetHeldGroundContext() == nil, 'held_ground starts nil')
    check(env.V2_SetHeldGroundContext(nil) == false, 'nil context returns false')
    check(env.V2_SetHeldGroundContext({ active = false }) == false, 'inactive context returns false')
    local zx, zy, zr = -3820, 2020, 2200
    local nan_val = math.huge - math.huge
    local raw_ctx = {
        active = true,
        locked_cps = { CAPTURE_POINT_ALLIED_01_000 = true },
        forward_cap_left = 4,
        unlock_in_s = 180,
        zones = {
            { cp = 'CAPTURE_POINT_ALLIED_01_000', owner = 'F2', x = zx, y = zy, radius = zr },
            { cp = 'BAD', owner = 'F2', x = 0, y = 0, radius = -50 },
            { cp = 'NAN', owner = 'F2', x = nan_val, y = 0, radius = 2200 },
            { cp = 'INF', owner = 'F2', x = 0, y = 0, radius = math.huge },
        },
    }
    check(env.V2_SetHeldGroundContext(raw_ctx) == true, 'active Held Ground context accepted')
    raw_ctx.forward_cap_left = 99
    raw_ctx.zones[1].x = 99999
    local stored = env.V2_BestAI_GetHeldGroundContext()
    check(stored ~= nil and stored.active == true and stored.forward_cap_left == 4, 'defensive copy kept cap')
    check(
        stored.unlock_in_s == 180 and stored.locked_cps.CAPTURE_POINT_ALLIED_01_000 == true,
        'locked_cps kept'
    )
    check(
        #stored.zones == 1 and stored.zones[1].x == zx,
        'invalid/NaN/inf zones filtered and valid zone copied'
    )
    check(env.V2_BestAI_State.held_ground == nil, 'held_ground stays volatile outside V2_BestAI_State')

    env.LoadGameplayData('AI.data.DefaultData')
    local spent = env.PreBattleManager:PurchaseTrenches(1, 2400, layout)
    check(type(spent) == 'number' and spent > 0 and st.created > 0, 'wrapper PurchaseTrenches succeeds with HG')
    check(
        count_in_circle(st.bstate.created, zx, zy, zr) == 0,
        'wrapper spawned zero works inside Held Ground zone'
    )
    check(
        env.V2_SetHeldGroundContext(nil) == false and env.V2_BestAI_GetHeldGroundContext() == nil,
        'nil clears'
    )
    check(env.V2_SetHeldGroundContext(raw_ctx) == true, 're-set before rollback')
    env.V2_BestAI_Rollback()
    check(env.V2_BestAI_GetHeldGroundContext() == nil, 'rollback clears volatile held_ground')
end

test_hq_matching_and_doctrine()
test_core_store_contract_and_reload()
test_kept_trenches_refusal_and_factions()
test_rotated_mortar_and_voter_denial()
test_seed_variety_and_template_normalization()
test_adapter_e1_probe_and_witness_fail_closed()
test_wrapper_trench_siting_wiring()
test_wrapper_bypass_and_missing_spawn_asset()
test_held_ground_nobuild_zones()
test_held_ground_context_receiver()
print('test_trench_siting: PASS')
