-- Stage 2/M3 Enemy Commander pre-battle artillery, fog-legal siege-fire targeting,
-- sector defence-floor / stormtrooper assault reservation, and stock-override detection tests.

local harness = { dofile('tools/lua/harness.lua') }
local make_fixture, check = harness[1], harness[2]
local lua_root = 'mod/Data/luaversions/current/lua/'
if type(arg[1]) == 'string' and arg[1] ~= '' then
    lua_root = arg[1]
end
local stock_root = nil
if type(arg[2]) == 'string' and arg[2] ~= '' then
    stock_root = arg[2]
end
local load_mod, make_env = make_fixture(stock_root)

local function load_isolated(subpath)
    local env = make_env()
    local before = {}
    for k in pairs(env) do
        before[k] = true
    end
    local mod = load_mod(lua_root .. subpath, env)
    for k in pairs(env) do
        check(before[k] == true, subpath .. ' leaked global: ' .. tostring(k))
    end
    return mod
end

local Core = load_isolated('V2/Core.lua')
local Store = load_isolated('V2/Store.lua')
local Util = load_isolated('V2/Util.lua')
local AttackRule = load_isolated('V2/Mechanics/enemy_commander_attack.lua')
local Data = load_isolated('V2/Mechanics/enemy_commander_prebattleData.lua')
local Rule = load_isolated('V2/Mechanics/enemy_commander_prebattle.lua')

local function deep_copy(v)
    if type(v) ~= 'table' then
        return v
    end
    local out = {}
    for k, val in pairs(v) do
        out[k] = deep_copy(val)
    end
    return out
end

local function has_id(list, id)
    for i = 1, #list do
        if list[i].id == id then
            return true
        end
    end
    return false
end

local function has_value(list, val)
    for i = 1, #list do
        if list[i] == val then
            return true
        end
    end
    return false
end

local function test_data_invariants_and_costs()
    check(Data.schema == 1, 'prebattleData schema == 1')
    check(Data.invariants.free_supply_supplement == 0, 'zero free Supply supplements')
    check(Data.invariants.persona_tilt_max == 0.15, 'persona tilt max locked at 15%')
    check(Data.siege.cost == 200, 'single source siege cost == 200')
    check(Data.siege.cooldown_s == 200.0, 'siege cooldown == 200s')
    check(Data.partition.enemy_arty_target_priority == 3, 'enemy arty priority raised to 3')
    check(Data.partition.stock_arty_target_priority == 7, 'stock arty priority recorded as 7')

    -- Verified stock XML TacticalPrice battery costs & separate tuning bombardment weight.
    check(Data.costs.light_arty == 70, 'light arty cost == 70')
    check(Data.costs.heavy_arty == 90, 'heavy arty cost == 90')
    check(Data.costs.siege_barrage == nil and Data.costs.bombardment_day == nil, 'no dead/duplicated costs')
    check(Data.prebattle.bombardment_day_cost == 60, 'tuning bombardment day weight == 60')

    -- All 4 Stage 4 personas present with multipliers strictly within [0.85, 1.15].
    check(#Data.persona_order == 4, 'exactly 4 Stage 4 personas configured')
    local expected_personas = {
        'IRON_BASTION',
        'ELASTIC_COUNTERPUNCHER',
        'OPERATIONAL_OPPORTUNIST',
        'SIEGE_BREAKER',
    }
    for i = 1, #expected_personas do
        local pid = expected_personas[i]
        local spec = Data.personas[pid]
        check(type(spec) == 'table', 'persona present: ' .. pid)
        for k, mult in pairs(spec) do
            check(
                type(mult) == 'number' and mult >= 0.85 and mult <= 1.15,
                string.format('%s.%s bounded in [0.85, 1.15]', pid, k)
            )
        end
    end
end

local function test_prebattle_supply_reserve_and_eras()
    local axis = { id = 101, x = 1200, y = 4800, kind = 'CONTROL_POINT' }

    local low_off = Rule.plan_prebattle_artillery({
        supply = 150,
        mode = 'offense',
        era = 'mid',
        planned_axis = axis,
    }, Data)
    check(low_off.light_batteries == 0 and low_off.heavy_batteries == 0, 'low supply buys 0 batteries')
    check(
        low_off.bombardment_days == 0 and low_off.bombardment_target == nil,
        'low supply runs 0 bombardment days'
    )
    check(low_off.total_cost == 0 and low_off.remaining_supply == 150, 'low supply preserves 100% live Supply')

    -- Non-finite planned_axis coordinates rejected cleanly.
    local nan_axis = Rule.plan_prebattle_artillery({
        supply = 1200,
        mode = 'offense',
        era = 'mid',
        planned_axis = { id = 999, x = 0 / 0, y = 100, kind = 'HQ' },
    }, Data)
    check(nan_axis.bombardment_target == nil, 'NaN planned_axis rejected cleanly')

    local eras = { 'early', 'mid', 'late' }
    local plans = {}
    for i = 1, #eras do
        local era = eras[i]
        local p = Rule.plan_prebattle_artillery({
            supply = 1400,
            mode = 'offense',
            era = era,
            planned_axis = axis,
            concrete_count = 2,
        }, Data)
        plans[era] = p
        local expected_cost = p.light_batteries * 70 + p.heavy_batteries * 90 + p.bombardment_days * 60
        check(p.total_cost == expected_cost, era .. ': exact cost accounting')
        check(p.remaining_supply >= p.reserve_floor, era .. ': respects live Supply reserve floor')
        check(p.light_batteries <= Data.eras[era].max_light, era .. ': respects light battery era cap')
        check(p.heavy_batteries <= Data.eras[era].max_heavy, era .. ': respects heavy battery era cap')
        check(
            p.bombardment_days >= 0 and p.bombardment_days <= Data.eras[era].max_bombardment_days,
            era .. ': bombardment days within era cap'
        )
        check(
            p.bombardment_days > 0 and p.bombardment_target ~= nil and p.bombardment_target.id == 101,
            era .. ': bombardment aimed at planned axis'
        )
    end
    check(plans.early.bombardment_days <= 2, 'early era caps bombardment at 2 days')
    check(plans.late.bombardment_days >= plans.early.bombardment_days, 'late era >= early bombardment days')
    check(plans.late.heavy_batteries >= plans.early.heavy_batteries, 'late era >= early heavy batteries')
end

local function test_prebattle_offense_vs_defense_and_personas()
    local axis = { id = 202, x = -800, y = 3500, kind = 'FIRING_TRENCH' }
    local works = {
        { id = 1, kind = 'SPUR_MG_CONCRETE', x = -700, y = 3550, hp = 600 },
        { id = 2, kind = 'SPUR_MORTAR_CONCRETE', x = -850, y = 3400, hp = 600 },
    }

    local def_low = Rule.plan_prebattle_artillery({
        supply = 210,
        mode = 'defense',
        era = 'mid',
        planned_axis = axis,
    }, Data)
    check(
        def_low.total_cost == 0 and def_low.remaining_supply == 210,
        'low-supply defence keeps all live Supply'
    )

    local def_high = Rule.plan_prebattle_artillery({
        supply = 1100,
        mode = 'defense',
        era = 'mid',
        planned_axis = axis,
        persona_id = 'IRON_BASTION',
    }, Data)
    local off_high = Rule.plan_prebattle_artillery({
        supply = 1100,
        mode = 'offense',
        era = 'mid',
        planned_axis = axis,
        enemy_works = works,
        persona_id = 'SIEGE_BREAKER',
    }, Data)
    check(def_high.light_batteries >= 1, 'high-supply defence buys light artillery')
    check(
        def_high.bombardment_days >= 1 and def_high.bombardment_days <= 2,
        'high-supply defence runs supply-scaled 1..2 day prep'
    )
    check(
        def_high.remaining_supply > off_high.remaining_supply,
        'defence holds larger live-battle Supply reserve than offense'
    )
    check(off_high.heavy_batteries >= def_high.heavy_batteries, 'offense buys >= heavy batteries vs concrete')
    check(
        off_high.bombardment_days >= def_high.bombardment_days,
        'offense runs >= bombardment days than defence'
    )

    local by_persona = {}
    for i = 1, #Data.persona_order do
        local pid = Data.persona_order[i]
        local p = Rule.plan_prebattle_artillery({
            supply = 650,
            mode = 'offense',
            era = 'late',
            planned_axis = axis,
            persona_id = pid,
        }, Data)
        check(p.persona_id == pid, 'plan records persona_id ' .. pid)
        check(p.remaining_supply >= p.reserve_floor, 'persona respects reserve floor: ' .. pid)
        by_persona[pid] = p
    end
    local sb = by_persona.SIEGE_BREAKER
    local op = by_persona.OPERATIONAL_OPPORTUNIST
    check(
        (sb.heavy_batteries + sb.bombardment_days) > (op.heavy_batteries + op.bombardment_days),
        'SIEGE_BREAKER invests more in heavy/bombardment than OPERATIONAL_OPPORTUNIST'
    )
    check(
        op.light_batteries >= sb.light_batteries,
        'OPERATIONAL_OPPORTUNIST invests >= light batteries vs SIEGE_BREAKER'
    )

    local carry_plan = Rule.plan_prebattle_artillery({
        supply = 320,
        mode = 'offense',
        era = 'mid',
        planned_axis = axis,
        existing_light = 1,
        existing_heavy = 1,
    }, Data)
    check(
        carry_plan.total_light_batteries >= 1 and carry_plan.total_heavy_batteries >= 1,
        'tracks existing batteries'
    )
    check(carry_plan.bombardment_days >= 1, 'existing batteries allow bombardment immediately')

    local tampered = deep_copy(Data)
    tampered.personas.SIEGE_BREAKER.heavy_mult = 5.0
    local clamped = Rule.plan_prebattle_artillery({
        supply = 650,
        mode = 'offense',
        era = 'late',
        planned_axis = axis,
        persona_id = 'SIEGE_BREAKER',
    }, tampered)
    check(
        clamped.heavy_batteries == sb.heavy_batteries and clamped.bombardment_days == sb.bombardment_days,
        'tampered persona tilt clamped to 15% bound'
    )
end

local function test_siege_target_gates_and_fog_honesty()
    local axis = { id = 1, x = 0, y = 4000, kind = 'CONTROL_POINT' }
    local works = {
        { id = 10, kind = 'WIRE', x = 50, y = 3900, hp = 1000 },
        { id = 11, kind = 'FIRING_TRENCH', x = 100, y = 4000, hp = 800 },
        { id = 12, kind = 'SPUR_MG_CONCRETE', x = 200, y = 4050, hp = 600 },
        { id = 13, kind = 'HQ', x = 0, y = 5200, hp = 1000 },
    }

    local early_res = Rule.score_siege_target({
        supply = 600,
        cooldown_s = 0,
        era = 'early',
        planned_axis = axis,
    }, works, {}, Data)
    check(not early_res.eligible and early_res.reason == 'era_unavailable', 'early era rejects siege fire')

    local low_sup = Rule.score_siege_target({ supply = 199, cooldown_s = 0, era = 'mid' }, works, {}, Data)
    check(not low_sup.eligible and low_sup.reason == 'insufficient_supply', 'siege requires Supply >= 200')
    local on_cd = Rule.score_siege_target({ supply = 500, cooldown_s = 12, era = 'mid' }, works, {}, Data)
    check(not on_cd.eligible and on_cd.reason == 'on_cooldown', 'siege requires cooldown == 0')

    -- Non-finite cooldown_s (NaN / +inf) MUST fail closed as on_cooldown.
    local nan_cd = Rule.score_siege_target({ supply = 500, cooldown_s = 0 / 0, era = 'mid' }, works, {}, Data)
    local inf_cd = Rule.score_siege_target(
        { supply = 500, cooldown_s = math.huge, era = 'mid' },
        works,
        {},
        Data
    )
    check(not nan_cd.eligible and nan_cd.reason == 'on_cooldown', 'NaN cooldown fails closed')
    check(not inf_cd.eligible and inf_cd.reason == 'on_cooldown', '+inf cooldown fails closed')

    -- Shared classifier rejects NON_COMBAT_NEEDLES, dead/0-HP works, and NaN coords, and matches COMMAND_TRENCH.
    local dirty_works = {
        { id = 90, type_name = 'TRENCH_HQ_SPAWNER_DUMMY', x = 0, y = 0, hp = 9999 },
        { id = 91, kind = 'HQ', x = 0, y = 100, hp = 0 },
        { id = 92, kind = 'HQ', x = 0, y = 100, alive = false, hp = 800 },
        { id = 93, kind = 'HQ', x = 0 / 0, y = 100, hp = 1000 },
        { id = 94, type_name = 'COMMAND_TRENCH_ALLIES', x = 250, y = 4100, hp = 900 },
    }
    local shared_res = Rule.score_siege_target(
        { supply = 600, cooldown_s = 0, era = 'late', classify_object = AttackRule.classify_object },
        dirty_works,
        {},
        Data
    )
    check(
        shared_res.eligible and shared_res.target.id == 94 and shared_res.target.kind == 'HQ',
        'shared classifier targets COMMAND_TRENCH HQ while rejecting dummy, 0-HP, dead, and NaN works'
    )

    -- Exact Supply == 200, cooldown == 0, even after 10 previous uses.
    local exact_ok = Rule.score_siege_target({
        supply = 200,
        cooldown_s = 0,
        era = 'mid',
        planned_axis = axis,
        uses_so_far = 10,
    }, works, {}, Data)
    check(exact_ok.eligible and exact_ok.reason == 'ok', 'siege fires at Supply == 200 and uses_so_far == 10')
    check(exact_ok.target.target_type == 'work' and exact_ok.target.id == 13, 'selects highest-value HQ work')

    local no_hq = { works[1], works[2], works[3] }
    local conc_res = Rule.score_siege_target({
        supply = 400,
        cooldown_s = 0,
        era = 'late',
        planned_axis = axis,
    }, no_hq, {}, Data)
    check(conc_res.eligible and conc_res.target.id == 12, 'prefers Concrete MG over open trench')

    local wire_only = Rule.score_siege_target(
        { supply = 400, cooldown_s = 0, era = 'late' },
        { works[1] },
        {},
        Data
    )
    check(not wire_only.eligible and wire_only.reason == 'no_valid_target', 'rejects bare wire for siege fire')

    local sb_s = Rule.score_siege_target(
        { supply = 500, cooldown_s = 0, era = 'late', persona_id = 'SIEGE_BREAKER' },
        { works[3] },
        {},
        Data
    )
    local op_s = Rule.score_siege_target(
        { supply = 500, cooldown_s = 0, era = 'late', persona_id = 'OPERATIONAL_OPPORTUNIST' },
        { works[3] },
        {},
        Data
    )
    check(sb_s.score > op_s.score, 'SIEGE_BREAKER scores siege work higher than OPERATIONAL_OPPORTUNIST')
end

local function test_siege_fog_honesty_and_massed_infantry()
    -- FOG HONESTY: 5 hidden unspotted enemy companies MUST be completely rejected.
    local hidden_inf = {
        { id = 501, type_name = 'COMPANY_INF_ALLIED_00', x = 0, y = 4000, visible = false },
        { id = 502, type_name = 'COMPANY_INF_ALLIED_00', x = 100, y = 4050, visible = false },
        { id = 503, type_name = 'COMPANY_INF_ALLIED_00', x = 150, y = 3980, visible = false },
        { id = 504, type_name = 'COMPANY_INF_ALLIED_00', x = 50, y = 4100 },
        { id = 505, type_name = 'COMPANY_INF_ALLIED_00', x = -80, y = 4020, visible = false },
    }
    local fog_res = Rule.score_siege_target(
        { supply = 600, cooldown_s = 0, era = 'late', classify_object = AttackRule.classify_object },
        hidden_inf,
        hidden_inf,
        Data
    )
    check(
        not fog_res.eligible and fog_res.reason == 'no_valid_target',
        'rejects hidden unspotted troops in fog'
    )

    -- Dead / 0-HP / NaN visible companies are excluded from massed infantry clusters.
    local dead_and_two = {
        { id = 601, x = 0, y = 4000, visible = true, hp = 1.0 },
        { id = 602, x = 100, y = 4020, visible = true, hp = 1.0 },
        { id = 603, x = 50, y = 4010, visible = true, hp = 0.0 },
        { id = 604, x = 60, y = 4015, visible = true, alive = false, hp = 1.0 },
        { id = 605, x = 0 / 0, y = 4015, visible = true, hp = 1.0 },
    }
    local too_few = Rule.score_siege_target(
        { supply = 600, cooldown_s = 0, era = 'late' },
        {},
        dead_and_two,
        Data
    )
    check(not too_few.eligible and too_few.reason == 'no_valid_target', 'rejects dead/0-HP/NaN companies')

    local four_vis = {
        { id = 601, type_name = 'COMPANY_INF_ALLIED_00', x = 1000, y = 3000, visible = true, hp = 1.0 },
        { id = 602, type_name = 'COMPANY_INF_ALLIED_00', x = 1200, y = 3000, visible = true, hp = 1.0 },
        { id = 603, type_name = 'COMPANY_INF_ALLIED_00', x = 1100, y = 3200, visible = true, hp = 1.0 },
        { id = 604, type_name = 'COMPANY_INF_ALLIED_00', x = 1100, y = 2800, visible = true, hp = 1.0 },
        { id = 605, type_name = 'COMPANY_INF_ALLIED_00', x = 1100, y = 3000, visible = false, hp = 1.0 },
    }
    local mass_res = Rule.score_siege_target({ supply = 600, cooldown_s = 0, era = 'late' }, {}, four_vis, Data)
    check(
        mass_res.eligible and mass_res.target.target_type == 'massed_infantry',
        'targets massed LOS-spotted infantry'
    )
    check(mass_res.target.company_count == 4, 'hidden 5th company excluded from cluster count')
    check(
        math.abs(mass_res.target.x - 1100) < 1e-6 and math.abs(mass_res.target.y - 3000) < 1e-6,
        'aims at visible cluster centroid'
    )
end

local function test_partition_sector_reserves_and_arty_priority()
    local companies = {
        {
            id = 1,
            role = 'infantry',
            type_name = 'COMPANY_INF_GERMAN_00',
            x = 0,
            y = 0,
            sector_id = 'S1',
            hp = 1.0,
        },
        {
            id = 2,
            role = 'mg',
            type_name = 'COMPANY_MG_GERMAN_00',
            x = 2000,
            y = 0,
            sector_id = 'S2',
            hp = 1.0,
        },
        { id = 3, type_name = 'COMPANY_INF_ANTITANK_00', x = 500, y = 200, hp = 0.9 },
        {
            id = 4,
            role = 'stormtrooper',
            type_name = 'COMPANY_GERMAN_STORMTROOPER_00',
            x = 100,
            y = 50,
            hp = 1.0,
        },
        { id = 5, role = 'infantry', type_name = 'COMPANY_ALLIED_GRENADIER_00', x = 200, y = 50, hp = 1.0 },
        { id = 6, type_name = 'COMPANY_TANK_A7V', x = 300, y = 0, hp = 1.0 },
        { id = 7, role = 'artillery', type_name = 'ARTILLERY_LIGHT_00', x = 0, y = -2000, hp = 1.0 },
        { id = 8, role = 'infantry', type_name = 'COMPANY_INF_GERMAN_00', x = 0, y = 0, hp = 0.0 },
    }
    -- Include duplicate S1 entry to verify deduplication merges without overwriting defenders.
    local sectors = {
        { id = 'S1', threatened = true, threat_level = 2.0, x = 0, y = 0 },
        { id = 'S1', threatened = true, threat_level = 2.5, min_defenders = 1, x = 0, y = 0 },
        { id = 'S2', threatened = true, threat_level = 1.5, x = 2000, y = 0 },
        { id = 'S3', threatened = false, threat_level = 0.0, x = 4000, y = 0 },
    }
    local part = Rule.partition_sector_reserves(companies, sectors, Data)
    check(
        #part.sector_assignments.S1 == 1 and part.sector_assignments.S1[1].id == 1,
        'duplicate S1 merged cleanly and keeps local defender'
    )
    check(
        #part.sector_assignments.S2 == 1 and part.sector_assignments.S2[1].id == 2,
        'S2 keeps its MG defender'
    )
    check(#part.defenders == 2, 'deduplicated threatened sectors allocate exact defender count')
    check(part.sector_assignments.S3 == nil, 'unthreatened S3 does not lock static defenders')
    check(#part.unmet_sectors == 0, 'all threatened sector floors met')
    check(#part.assault_reserve == 2, 'stormtrooper + grenadier both reserved for assault')
    check(
        has_id(part.assault_reserve, 4) and has_id(part.assault_reserve, 5),
        'assault reserve has IDs 4 and 5'
    )
    check(
        not has_id(part.defenders, 4) and not has_id(part.defenders, 5),
        'assault specialists never pinned to defense'
    )
    check(not has_id(part.defenders, 8) and not has_id(part.offensive_pool, 8), 'dead company excluded')
    check(
        has_id(part.offensive_pool, 3) and has_id(part.offensive_pool, 6),
        'anti-tank inf without role + tank without role routed to offensive_pool (not support)'
    )
    check(#part.support_units == 1 and part.support_units[1].id == 7, 'only artillery in support_units')
    check(part.enemy_arty_target_priority == 3, 'enemy artillery targeting priority raised to 3')
    check(part.stock_arty_target_priority == 7, 'stock artillery priority reference preserved as 7')
    check(part.target_priorities.enemy_artillery == 3, 'target_priorities exposes enemy_artillery = 3')

    -- Anti-tank infantry without role fills a threatened sector defence floor.
    local at_part = Rule.partition_sector_reserves(
        { { id = 31, type_name = 'COMPANY_INF_ANTITANK_00', x = 10, y = 10, hp = 1.0 } },
        { { id = 'AT', threatened = true, threat_level = 2.0, x = 0, y = 0 } },
        Data
    )
    check(
        #at_part.sector_assignments.AT == 1 and at_part.sector_assignments.AT[1].id == 31,
        'anti-tank infantry classified as line_defender without role'
    )

    -- Scarcity test: 3 threatened sectors, only 1 line infantry + 2 stormtroopers.
    local scarce_cos = {
        { id = 21, role = 'infantry', x = 0, y = 0, hp = 1.0 },
        { id = 22, role = 'stormtrooper', x = 0, y = 0, hp = 1.0 },
        { id = 23, type_name = 'COMPANY_GRENADIER_01', x = 0, y = 0, hp = 1.0 },
    }
    local scarce_secs = {
        { id = 'A', threatened = true, threat_level = 3.0, x = 0, y = 0 },
        { id = 'B', threatened = true, threat_level = 2.0, x = 1000, y = 0 },
        { id = 'C', threatened = true, threat_level = 1.0, x = 2000, y = 0 },
    }
    local scarce = Rule.partition_sector_reserves(scarce_cos, scarce_secs, Data)
    check(
        #scarce.sector_assignments.A == 1 and scarce.sector_assignments.A[1].id == 21,
        'highest threat A gets defender'
    )
    check(#scarce.assault_reserve == 2, 'stormtroopers stay reserved even under infantry scarcity')
    check(
        #scarce.unmet_sectors == 2
            and has_value(scarce.unmet_sectors, 'B')
            and has_value(scarce.unmet_sectors, 'C'),
        'unmet B and C reported'
    )
end

local function test_detect_stock_override()
    local stock_init = function() end
    local stock_purchase = function() end
    local stock_scout = function() end
    local stock_env = {
        InitializeAI = stock_init,
        PreBattleManager = {
            PurchaseArtillery = stock_purchase,
            Supplement = function() end,
        },
        OffenseManager = {
            ScoutCheck = stock_scout,
        },
    }

    local ok_list = Rule.detect_stock_override({
        'InitializeAI',
        'PreBattleManager.PurchaseArtillery',
        'OffenseManager.ScoutCheck',
    }, stock_env)
    check(not ok_list.overridden and #ok_list.missing == 0, 'intact stock list check reports not overridden')
    check(ok_list.receipt == 'stock_intact' and ok_list.checked == 3, 'intact receipt and checked count')

    local miss_list = Rule.detect_stock_override({
        'InitializeAI',
        'DefenseManager',
        'PreBattleManager.MissingMethod',
    }, stock_env)
    check(miss_list.overridden and #miss_list.missing == 2, 'reports both missing symbols')
    check(has_value(miss_list.missing, 'DefenseManager'), 'missing contains DefenseManager')
    check(has_value(miss_list.missing, 'PreBattleManager.MissingMethod'), 'missing contains dotted symbol')

    -- Mixed list + map table checks BOTH list and map entries, and flags unsupported spec types.
    local mixed_spec = { 'InitializeAI' }
    mixed_spec['OffenseManager.ScoutCheck'] = false
    mixed_spec['PreBattleManager.PurchaseArtillery'] = 42
    local mixed_res = Rule.detect_stock_override(mixed_spec, stock_env)
    check(mixed_res.overridden and mixed_res.checked == 3, 'mixed list+map checks all 3 entries')
    check(
        has_value(mixed_res.type_mismatch, 'OffenseManager.ScoutCheck')
            and has_value(mixed_res.type_mismatch, 'PreBattleManager.PurchaseArtillery'),
        'unsupported false/number specs flagged as type_mismatch'
    )

    local modded_env = {
        InitializeAI = function() end,
        PreBattleManager = {
            PurchaseArtillery = stock_purchase,
            Supplement = function() end,
        },
        OffenseManager = 'corrupted_by_mod',
    }
    local map_res = Rule.detect_stock_override({
        InitializeAI = stock_init,
        ['PreBattleManager.PurchaseArtillery'] = stock_purchase,
        OffenseManager = 'table',
        PreBattleManager = { expected_type = 'table', keys = { 'PurchaseArtillery', 'MissingKey' } },
    }, modded_env)
    check(map_res.overridden, 'modded stock environment flagged as overridden')
    check(has_value(map_res.replaced, 'InitializeAI'), 'replaced function detected')
    check(has_value(map_res.type_mismatch, 'OffenseManager'), 'type mismatch detected')
    check(has_value(map_res.missing, 'PreBattleManager.MissingKey'), 'missing nested key detected')
    check(
        string.find(map_res.receipt, 'stock_override_detected:', 1, true) == 1,
        'structured override receipt emitted'
    )

    local nil_res = Rule.detect_stock_override({ 'InitializeAI', 'OffenseManager' }, nil)
    check(nil_res.overridden and #nil_res.missing == 2, 'nil actual_table reports all expected symbols missing')
end

local function test_core_store_contract_and_reload()
    local silent = function() end
    local cfg = { schema = 3, log_prefix = 'M3 ', enabled = true, effects = false, receipt = false }
    cfg.max_active, cfg.max_round = 1, 50
    local runtime = {
        modules = { { rule = Rule, data = Data } },
        log = { result = silent, candidate = silent, ignored = silent, event = silent },
        config = cfg,
        core = Core,
        store = Store,
        util = Util,
    }
    local root = Store.start(runtime, 0, nil, false)
    check(Rule.id == 'enemy_commander_prebattle' and Rule.version == 1, 'V2/Core rule metadata')
    Core.dispatch(runtime, root, {
        kind = 'prebattle_plan',
        round = 0,
        payload = {
            supply = 1000,
            mode = 'offense',
            era = 'late',
            persona_id = 'SIEGE_BREAKER',
            planned_axis = { id = 77, x = 500, y = 4200, kind = 'CONTROL_POINT' },
        },
    })
    -- Polling siege_decide repeatedly MUST NOT increment siege_uses without confirmed siege_fired.
    for _ = 1, 3 do
        Core.dispatch(runtime, root, {
            kind = 'siege_decide',
            round = 0,
            payload = {
                ctx = { supply = 900, cooldown_s = 0, era = 'late', persona_id = 'SIEGE_BREAKER' },
                enemy_works = { { id = 'mg1', kind = 'SPUR_MG_CONCRETE', x = 0, y = 0, hp = 600 } },
            },
        })
    end
    local slot = root.slots.enemy_commander_prebattle
    check(slot.data.siege_uses == 0, 'siege_decide never mutates siege_uses before confirmed receipt')
    Core.dispatch(runtime, root, { kind = 'siege_fired', round = 0, payload = { confirmed = false } })
    check(slot.data.siege_uses == 0, 'unconfirmed siege_fired does not increment siege_uses')
    Core.dispatch(runtime, root, { kind = 'siege_fired', round = 0, payload = { confirmed = true } })
    check(slot.data.siege_uses == 1, 'confirmed siege_fired increments siege_uses once')

    Core.dispatch(runtime, root, {
        kind = 'reserve_partition',
        round = 0,
        payload = {
            companies = {
                { id = 1, role = 'infantry', alive = true, x = 0, y = 0 },
                { id = 2, role = 'stormtrooper', alive = true, x = 0, y = 0 },
            },
            sectors = { { id = 'S1', threatened = true, threat_level = 2.0, x = 0, y = 0 } },
        },
    })
    check(slot and not slot.disabled, 'Core dispatch keeps slot valid')
    check(
        slot.data.last_plan.mode == 'offense'
            and slot.data.last_plan.bombardment_target ~= nil
            and slot.data.last_plan.bombardment_target.id == 77,
        'plan + actionable bombardment_target persisted in V2/Store'
    )
    check(
        slot.data.last_siege.eligible == true and slot.data.last_siege.target_id == 'mg1',
        'actionable siege target persisted in V2/Store'
    )
    check(
        slot.data.last_partition.sector_assignments.S1[1] == 1
            and slot.data.last_partition.defenders[1] == 1
            and slot.data.last_partition.assault_reserve[1] == 2
            and slot.data.last_partition.offensive_pool[1] == 2,
        'actionable partition ID lists persisted in V2/Store'
    )

    local reloaded = Store.start(runtime, 0, Util.copy(root), true)
    check(reloaded.slots.enemy_commander_prebattle.data.siege_uses == 1, 'Store reload preserves state')

    -- Negative M.valid & corrupt-reload tests.
    check(Rule.valid({ siege_uses = false }, Data, 0, Util) == false, 'rejects boolean siege_uses')
    check(Rule.valid({ siege_uses = 1001 }, Data, 0, Util) == false, 'rejects siege_uses > 1000')
    check(Rule.valid({
        last_plan = {
            mode = 'offense',
            era = 'mid',
            light_batteries = 1,
            heavy_batteries = 0,
            bombardment_days = 0,
            total_cost = 70,
            reserve_floor = 180,
            remaining_supply = -1,
        },
    }, Data, 0, Util) == false, 'rejects negative remaining_supply')
    check(Rule.valid({
        last_siege = { eligible = true, reason = 'ok', cost = 200, target_id = 'mg1', target_x = 0 / 0 },
    }, Data, 0, Util) == false, 'rejects NaN / incomplete siege target coordinates')
    local corrupt = Util.copy(root)
    corrupt.slots.enemy_commander_prebattle.data.siege_uses = false
    local ok_bad = pcall(Store.start, runtime, 0, corrupt, true)
    check(not ok_bad, 'corrupt reload rejected fail-closed by Store.start')
end

test_data_invariants_and_costs()
test_prebattle_supply_reserve_and_eras()
test_prebattle_offense_vs_defense_and_personas()
test_siege_target_gates_and_fog_honesty()
test_siege_fog_honesty_and_massed_infantry()
test_partition_sector_reserves_and_arty_priority()
test_detect_stock_override()
test_core_store_contract_and_reload()

print('test_enemy_commander_prebattle: ALL PASSED')
