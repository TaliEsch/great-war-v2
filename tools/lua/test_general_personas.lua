-- Stage 4 General Personas offline test suite:
-- 4 locked poles (6/6 pairs distinct), zero stat cheats, seeded Park-Miller PRNG variety,
-- anti-repeat rotation, decaying [0.85, 1.30] player-habit adaptation, bounded 15%
-- fire-support margin, Save/Load V2/Store persistence, and tactical/strategic wiring.

local make_fixture, check = dofile('tools/lua/harness.lua')
local lua_root = (type(arg[1]) == 'string' and arg[1] ~= '') and arg[1] or 'mod/Data/luaversions/current/lua/'
local stock_root = type(arg[2]) == 'string' and arg[2]:match('.+') or nil
local load_mod, make_env = make_fixture(stock_root)

local function load_mod_file(subpath)
    return load_mod(lua_root .. subpath, make_env())
end

local Core = load_mod_file('V2/Core.lua')
local Store = load_mod_file('V2/Store.lua')
local Util = load_mod_file('V2/Util.lua')
local PersonasData = load_mod_file('V2/Mechanics/general_personasData.lua')
local Personas = load_mod_file('V2/Mechanics/general_personas.lua')
local AttackData = load_mod_file('V2/Mechanics/enemy_commander_attackData.lua')
local AttackRule = load_mod_file('V2/Mechanics/enemy_commander_attack.lua')
local StratData = load_mod_file('V2/Mechanics/enemy_commander_strategicData.lua')
local StratRule = load_mod_file('V2/Mechanics/enemy_commander_strategic.lua')

local function make_runtime()
    local noop = function() end
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 personas ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 2,
            max_round = 1000,
        },
        core = Core,
        store = Store,
        util = Util,
        log = { result = noop, candidate = noop, ignored = noop, event = noop },
        modules = { { rule = Personas, data = PersonasData } },
    }
end

local function test_locked_poles_distinct_and_fair()
    check(Personas.valid_personas(PersonasData), 'valid_personas passes on canonical data')
    check(#PersonasData.order == 4, 'exactly 4 locked personas')
    check(PersonasData.invariants.persona_margin == 0.15, 'fire-support margin locked at 15%')
    check(PersonasData.invariants.habit_weight_min == 0.85, 'habit weight min 0.85')
    check(PersonasData.invariants.habit_weight_max == 1.30, 'habit weight max 1.30')
    check(PersonasData.invariants.damage_mult == 1.0, 'zero damage cheat')
    check(PersonasData.invariants.health_mult == 1.0, 'zero health cheat')
    check(PersonasData.invariants.supply_mult == 1.0, 'zero supply cheat')
    check(PersonasData.invariants.allow_def_bomber == false, 'zero defensive bombers')

    -- Verify 6/6 persona pairs differ on >= 2 locked poles and on primary fire support.
    local pair_count = 0
    for i = 1, 3 do
        local pi = PersonasData.personas[PersonasData.order[i]]
        for j = i + 1, 4 do
            local pj = PersonasData.personas[PersonasData.order[j]]
            pair_count = pair_count + 1
            local diffs = 0
            for k, v in pairs(pi.locked_poles) do
                if pj.locked_poles[k] ~= v then
                    diffs = diffs + 1
                end
            end
            check(diffs >= 2, string.format('pair %s vs %s differs on >=2 locked poles', pi.id, pj.id))
            check(
                pi.fire_prefs[1] ~= pj.fire_prefs[1],
                string.format('pair %s vs %s differs on primary fire pref', pi.id, pj.id)
            )
        end
    end
    check(pair_count == 6, 'all 6/6 persona pairs verified')

    -- Negative check: cheating damage_mult or colliding locked poles must fail validation.
    local bad_cheat = Util.copy(PersonasData)
    bad_cheat.invariants.damage_mult = 1.15
    check(not Personas.valid_personas(bad_cheat), 'rejects stat cheat')

    local bad_pole = Util.copy(PersonasData)
    bad_pole.personas.SIEGE_BREAKER.locked_poles = Util.copy(bad_pole.personas.IRON_BASTION.locked_poles)
    check(not Personas.valid_personas(bad_pole), 'rejects duplicate locked poles')
end

local function test_seeded_prng_variety_and_anti_repeat()
    local rt = make_runtime()
    local seen = {}
    local unique = 0
    for seed = 1, 40 do
        local root = Store.start(rt, 0, nil, false)
        Core.dispatch(rt, root, {
            kind = 'persona_select',
            round = 0,
            payload = { seed = seed * 37, region = seed % 12, battle_index = 1, scope = 'adaptive' },
        })
        local pid = root.slots.general_personas.data.persona_id
        if not seen[pid] then
            seen[pid] = true
            unique = unique + 1
        end
    end
    check(unique == 4, 'seeded PRNG selects all 4 personas across seeds')

    -- Determinism: identical seed + inputs yield identical persona & PRNG state.
    local r1 = Store.start(rt, 0, nil, false)
    local r2 = Store.start(rt, 0, nil, false)
    local ev = {
        kind = 'persona_select',
        round = 0,
        payload = { seed = 1916, faction = 'German', region = 19, battle_index = 2, scope = 'adaptive' },
    }
    Core.dispatch(rt, r1, ev)
    Core.dispatch(rt, r2, ev)
    check(
        r1.slots.general_personas.data.persona_id == r2.slots.general_personas.data.persona_id,
        'deterministic persona selection'
    )
    check(
        r1.slots.general_personas.data.prng_state == r2.slots.general_personas.data.prng_state,
        'deterministic PRNG state'
    )

    -- Anti-repeat rotation: consecutive adaptive selections never repeat prev persona.
    local prev = r1.slots.general_personas.data.persona_id
    for b = 3, 12 do
        Core.dispatch(rt, r1, {
            kind = 'persona_select',
            round = 0,
            payload = { seed = 1916, region = 19, battle_index = b, scope = 'adaptive' },
        })
        local cur = r1.slots.general_personas.data.persona_id
        check(cur ~= prev, 'adaptive rotation avoids immediate repeat at battle ' .. b)
        prev = cur
    end
end

local function test_decaying_habit_weights_bounds_and_reload()
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    for _ = 1, 10 do
        Core.dispatch(rt, root, {
            kind = 'habit_observe',
            round = 0,
            payload = { habit = 'fortified_turtling' },
        })
    end
    local st = root.slots.general_personas.data
    check(st.habit_tag == 'fortified_turtling', 'habit tag tracks repeated turtling')
    check(
        st.weights.wire_breach_w > 1.15 and st.weights.wire_breach_w <= 1.30,
        'wire_breach_w scaled in (1.15, 1.30]'
    )
    check(
        st.p_weights.SIEGE_BREAKER > 1.15 and st.p_weights.SIEGE_BREAKER <= 1.30,
        'SIEGE_BREAKER boosted <= 1.30'
    )
    check(st.p_weights.IRON_BASTION >= 0.85 and st.p_weights.IRON_BASTION < 1.0, 'IRON_BASTION nudged >= 0.85')

    -- Save/Load round-trip via Store.start(..., saved, true) preserves exact weights & PRNG state.
    local saved = Util.copy(root)
    local loaded = Store.start(rt, 0, saved, true)
    check(loaded.slots.general_personas.disabled ~= true, 'Store reload accepts valid persona state')
    check(
        math.abs(loaded.slots.general_personas.data.weights.wire_breach_w - st.weights.wire_breach_w) < 1e-9,
        'reload preserves exact habit weights'
    )

    -- Decay returns weights monotonically toward 1.0 and back to balanced.
    local before_w = loaded.slots.general_personas.data.weights.wire_breach_w
    for _ = 1, 20 do
        Core.dispatch(rt, loaded, { kind = 'habit_decay', round = 0, payload = {} })
    end
    local decayed = loaded.slots.general_personas.data
    check(decayed.weights.wire_breach_w < before_w, 'habit weight decays toward 1.0')
    check(
        decayed.weights.wire_breach_w >= 0.85 and decayed.weights.wire_breach_w <= 1.30,
        'decayed weight in bounds'
    )
    check(decayed.habit_tag == 'balanced', 'habit tag returns to balanced after decay')

    -- Out-of-bounds tampered habit weight is rejected by valid().
    local bad_st = Util.copy(st)
    bad_st.weights.wire_breach_w = 1.50
    check(not Personas.valid(bad_st, PersonasData, 0, Util), 'valid() rejects weight > 1.30')
end

local function test_bounded_15pct_fire_margin_and_attack_modifiers()
    local late = AttackData.eras.late
    local assets = {
        light_ready = true,
        heavy_ready = true,
        rolling_ready = true,
        smoke_ready = true,
        airburst_ready = true,
        gas_ready = true,
        siege_ready = true,
        bomber_ready = true,
        wave_advancing = false,
        smoke_active = false,
    }
    local targets = {
        { kind = 'SPUR_MG_CONCRETE', x = 0, y = 4000, must_destroy = true },
        { kind = 'FIRING_TRENCH', x = 0, y = 4000 },
        { kind = 'SPUR_MG', x = 0, y = 4000 },
    }
    local chosen_by_persona = {}
    for _, pid in ipairs(PersonasData.order) do
        chosen_by_persona[pid] = {}
        -- Confirm persona_fire_prefs in AttackData matches general_personasData verbatim.
        local a_prefs = AttackData.persona_fire_prefs[pid]
        local p_prefs = Personas.get_fire_prefs(PersonasData, pid)
        check(a_prefs and p_prefs and #a_prefs == #p_prefs, 'fire_prefs length synced for ' .. pid)
        for pi = 1, #p_prefs do
            check(a_prefs[pi] == p_prefs[pi], 'fire_prefs[' .. pi .. '] synced for ' .. pid)
        end
        for ti = 1, #targets do
            local spec, sc, best =
                AttackRule.select_fire_support(AttackData, targets[ti], late, 700, assets, pid)
            check(spec ~= nil and best > 0, 'fire support selected for ' .. pid)
            check(sc >= best * (1.0 - 0.15) - 1e-9, 'fire support within 15% margin for ' .. pid)
            chosen_by_persona[pid][ti] = spec.id
        end
    end
    -- On Concrete MG with plentiful supply (700), personas pick distinct favoured options within 15% of 1.00:
    -- SIEGE_BREAKER -> heavy_area (1.00), IRON_BASTION -> smoke (0.92) or airburst (0.87),
    -- ELASTIC_COUNTERPUNCHER -> bomber_offense (0.88), etc.
    check(
        chosen_by_persona.SIEGE_BREAKER[1] ~= chosen_by_persona.IRON_BASTION[1]
            or chosen_by_persona.SIEGE_BREAKER[2] ~= chosen_by_persona.OPERATIONAL_OPPORTUNIST[2],
        'personas produce distinct fire-support choices within the 15% margin'
    )

    -- Wire-breach preference elevates WIRE above FIRING_TRENCH when siege/turtling wire_breach_weight >= 1.15.
    local axis = { id = 1, x = 0, y = 5000, kind = 'CONTROL_POINT' }
    local works = {
        { id = 2, kind = 'FIRING_TRENCH', x = 100, y = 5000, suppressed = false, destroyed = false },
        { id = 3, kind = 'WIRE', x = 200, y = 5000, suppressed = false, destroyed = false },
    }
    local default_tgt = AttackRule.select_prep_target(AttackData, works, {}, axis, nil)
    check(default_tgt and default_tgt.kind == 'FIRING_TRENCH', 'default prep prefers FIRING_TRENCH over WIRE')
    local siege_mods = Personas.get_attack_modifiers(PersonasData, { persona_id = 'SIEGE_BREAKER' })
    check(siege_mods.wire_breach_weight >= 1.15, 'SIEGE_BREAKER raises wire_breach_weight')
    local siege_tgt = AttackRule.select_prep_target(AttackData, works, {}, axis, siege_mods)
    check(siege_tgt and siege_tgt.kind == 'WIRE', 'SIEGE_BREAKER wire-breach bias elevates WIRE target')
end

local function test_strategic_building_persona_mult_respects_rails()
    local base_ctx = {
        surrounded = false,
        frontline = true,
        my_inf = 5,
        my_tanks = 2,
        my_arty = 1,
        my_air = 2,
        total_corps = 10,
        planned_target_corps = 4,
        is_planned_atk = true,
        enemy_max_inf = 4,
        enemy_air = 1,
        fatigue = 0,
        heat = 1.2,
        stars_lost = 0,
        sup_bank = 1000,
        game_round = 5,
        conn_cnt = 4,
        existing_count = 1,
        depot_lvl = 1,
        category = 'Airfield',
        cost = 500,
        cur_lvl = 0,
        next_lvl = 1,
    }
    local m_elastic = Personas.get_strategic_building_mult(
        PersonasData,
        { persona_id = 'ELASTIC_COUNTERPUNCHER' },
        'Airfield'
    )
    local m_bastion =
        Personas.get_strategic_building_mult(PersonasData, { persona_id = 'IRON_BASTION' }, 'Airfield')
    check(
        m_elastic > m_bastion and m_elastic <= 1.30 and m_bastion >= 0.85,
        'strategic mult bounded and distinct'
    )

    local c1 = Util.copy(base_ctx)
    c1.persona_mult = m_elastic
    local c2 = Util.copy(base_ctx)
    c2.persona_mult = m_bastion
    local s1 = StratRule.score_building_candidate(c1, StratData)
    local s2 = StratRule.score_building_candidate(c2, StratData)
    check(s1 > s2, 'ELASTIC_COUNTERPUNCHER scores Airfield higher than IRON_BASTION')

    -- Rail preservation: airless region still returns -1 even with maximum persona_mult.
    local airless = Util.copy(c1)
    airless.my_air = 0
    airless.persona_mult = 1.30
    local s_airless = StratRule.score_building_candidate(airless, StratData)
    check(s_airless < 0, 'Stage 6b rail preserved: airless Airfield stays rejected')
end

local function noop_mock(...)
    return select('#', ...) >= 0
end

local function make_strategic_env(hm_size, hm)
    local senv = make_env()
    senv.PGGame = {}
    senv.PGAI = {}
    senv.require = function(key)
        if key == 'AI.TGWStrategicAI' then
            senv.TGWStrategicAI = {
                GameRound = hm_size > 0 and 2 or 3,
                StrategicGoldBalance = 2200,
                TotalOwnedRegions = 40,
                HeatMapSize = hm_size,
                HeatMap = hm,
                UpdateCurrency = noop_mock,
                OnAIClearedToStart = noop_mock,
            }
            senv.InitializeAI = noop_mock
            return true
        end
        return load_mod(lua_root .. key:gsub('%.', '/') .. '.lua', senv)
    end
    load_mod(lua_root .. 'AI/V2_BestAI_Strategic.lua', senv)
    return senv
end

local function test_strategic_persona_pg_load_reload(saved_strat, saved_persona_id)
    local reload_seen = {}
    local senv2 = make_strategic_env(0, nil)
    senv2.V2_BestAI_Strat_AttachWitness({
        on_save_loaded = function(ok)
            reload_seen.ok = ok
        end,
    })
    senv2.V2_BestAI_StratState = saved_strat
    senv2.TGWStrategicAI.OnAIClearedToStart(nil, { self = senv2.TGWStrategicAI })
    local rroot = senv2.V2_BestAI_Strat_StoreRoot()
    local rpst = rroot and rroot.slots and rroot.slots.general_personas and rroot.slots.general_personas.data
    check(reload_seen.ok == true, 'strategic PG_Load with personas loaded validated cleanly')
    check(
        rpst and rpst.persona_id == saved_persona_id and (rpst.observations or 0) == 1,
        'persisted persona reloaded'
    )
    -- Second distinct strategic turn with balanced heatmap decays habit weights without adding an observation.
    local w_before = rpst.weights.doctrine_w
    senv2.TGWStrategicAI.GameRound = 4
    senv2.TGWStrategicAI.OnAIClearedToStart(nil, { self = senv2.TGWStrategicAI })
    local rpst2 = senv2.V2_BestAI_Strat_StoreRoot().slots.general_personas.data
    check(
        rpst2.observations == 1 and rpst2.weights.doctrine_w < w_before,
        '2nd balanced turn decays habit weights'
    )
end

local function make_tactical_habit_game(enemy_objs)
    return {
        Get_Is_Campaign = function()
            return true
        end,
        Get_Current_Game_Phase = function()
            return 'LiveBattle'
        end,
        Get_Player_Currency = function()
            return 1000
        end,
        Get_Player_Object = function(id)
            return id
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Get_Object_ID = function(o)
            return o.id
        end,
        Is_Object_Valid = function()
            return true
        end,
        Get_Object_Position = function(o)
            return { X = o.x, Y = o.y }
        end,
        Get_Object_Type_Name = function(o)
            return o.tname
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
        Get_Object_Health = function()
            return 100
        end,
        Get_Object_Max_Health = function()
            return 100
        end,
        Is_Object_In_State = function()
            return false
        end,
        Is_Object_Revealed_To_Player = function()
            return true
        end,
        Collect_Objects_In_Range_Of_Point = function()
            return enemy_objs
        end,
        Get_All_Objects_For_Player = function(p)
            return p == 2 and enemy_objs or {}
        end,
        Is_Structure_Type = function(o)
            return o.cls == 'Building'
        end,
    }
end

local function test_tactical_habit_tick_latch(tenv, troot, enemy_objs)
    -- Tick 2 (balanced enemy works): habit_observed stays unlatched and observations stays 0.
    tenv.V2_BestAI_State.mode = 'attack'
    tenv.V2_BestAI_State.attack_ticks = 1
    tenv.V2_BestAI_DefenseTick()
    local gslot = troot.slots.general_personas.data
    check(
        tenv.V2_BestAI_State.attack_ticks == 2
            and tenv.V2_BestAI_State.habit_observed ~= true
            and (gslot.observations or 0) == 0,
        'balanced tick executes and keeps habit_observed open'
    )
    -- Tick 3 (3+ revealed enemy wire works): classifies fortified_turtling and latches habit_observed.
    for i = 1, 3 do
        enemy_objs[#enemy_objs + 1] = {
            id = 200 + i,
            owner = 2,
            cls = 'Building',
            tname = 'GRID_PLACE_BARBWIRE_00',
            x = 100 * i,
            y = 4000,
        }
    end
    tenv.V2_BestAI_DefenseTick()
    local gslot2 = troot.slots.general_personas.data
    check(
        tenv.V2_BestAI_State.habit_observed == true
            and gslot2.observations == 1
            and gslot2.habit_tag == 'fortified_turtling',
        'non-balanced tick latches habit_observed with observations == 1'
    )
end

local function test_tactical_and_strategic_wrapper_wiring()
    -- Tactical wrapper loads general_personas natively, registers its slot, and syncs persona_id.
    local enemy_objs = {
        { id = 101, owner = 2, cls = 'Building', tname = 'FIRING_TRENCH_BASIC_ALLIES', x = 0, y = 5000 },
    }
    local tenv = make_env()
    tenv.PGGame = make_tactical_habit_game(enemy_objs)
    tenv.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return 2
        end,
    }
    tenv.Misc = {}
    tenv.AIData = {
        AIPlayer = 1,
        EnemyPlayer = 2,
        HumanPlayer = 2,
        GamePhase = 'GAME_PHASE_TACTICAL_BATTLE',
        IsNotHistorical = true,
        TutorialActive = false,
        StrategicContext = 'ATTACK',
        AttackTargets = { Targets = enemy_objs },
    }
    tenv.require = function(key)
        if key == 'AI.TGWAI' then
            tenv.InitializeAI = noop_mock
            tenv.LoadGameplayData = noop_mock
            tenv.OffenseManager = {
                Init = noop_mock,
                Director = noop_mock,
                ScoutCheck = noop_mock,
            }
            return true
        end
        return load_mod(lua_root .. key:gsub('%.', '/') .. '.lua', tenv)
    end
    load_mod(lua_root .. 'AI/V2_BestAI_Tactical.lua', tenv)
    local troot = tenv.V2_BestAI_StoreRoot()
    check(
        troot and troot.slots and troot.slots.general_personas ~= nil,
        'tactical Store natively loads general_personas slot'
    )
    tenv.OffenseManager:Init(1, {})
    local gslot = troot.slots.general_personas.data
    local cslot = troot.slots.enemy_commander.data
    check(gslot and type(gslot.persona_id) == 'string', 'tactical persona selected via PRNG')
    check(cslot and cslot.persona_id == gslot.persona_id, 'tactical enemy_commander synced to persona_id')
    test_tactical_habit_tick_latch(tenv, troot, enemy_objs)

    -- Strategic wrapper loads general_personas optionally, registers its slot, and runs per-turn habit updates.
    local senv = make_strategic_env(2, {
        [0] = {
            RegionID = 10,
            AIOwned = true,
            FrontLine = true,
            AttackedThisTurn = true,
            Fatigue = 1,
        },
        [1] = {
            RegionID = 11,
            AIOwned = true,
            FrontLine = true,
            AttackedThisTurn = true,
            Fatigue = 2,
        },
    })
    local sroot = senv.V2_BestAI_Strat_StoreRoot()
    check(
        sroot and sroot.slots and sroot.slots.general_personas ~= nil,
        'strategic Store has general_personas slot'
    )
    senv.InitializeAI(1, 'CENTRAL_POWERS')
    senv.TGWStrategicAI.OnAIClearedToStart(nil, { self = senv.TGWStrategicAI })
    local spst = sroot.slots.general_personas.data
    check(
        spst and spst.habit_tag == 'reckless_flank_rush' and (spst.observations or 0) == 1,
        'strategic habit observed'
    )
    test_strategic_persona_pg_load_reload(Util.copy(senv.V2_BestAI_StratState), spst.persona_id)

    -- Pure habit classifiers (fog-legal inputs only).
    check(
        Personas.classify_tactical_habit({ wire_count = 3 }) == 'fortified_turtling',
        'tactical wire -> turtling'
    )
    check(Personas.classify_tactical_habit({ close_spotted = 3 }) == 'reckless_flank_rush', 'tactical rush')
    check(Personas.classify_tactical_habit({ battle_losses = 4.5 }) == 'attrition_grind', 'tactical grind')
    check(Personas.classify_tactical_habit({}) == 'balanced', 'tactical default balanced')
    check(Personas.classify_strategic_habit({ attacked_regions = 2 }) == 'reckless_flank_rush', 'strat rush')
    check(Personas.classify_strategic_habit({ high_fatigue_regions = 2 }) == 'attrition_grind', 'strat grind')
    check(
        Personas.classify_strategic_habit({ front_count = 4, attacked_regions = 0 }) == 'fortified_turtling',
        'strat turtle'
    )
    check(Personas.classify_strategic_habit({}) == 'balanced', 'strat default balanced')

    -- Each persona owns at least one strictly unique top strategic building signature.
    check(
        Personas.is_unique_building_signature(PersonasData, 'IRON_BASTION', 'Hospital'),
        'IRON_BASTION owns Hospital'
    )
    check(
        not Personas.is_unique_building_signature(PersonasData, 'SIEGE_BREAKER', 'Hospital'),
        'SIEGE does not own Hospital'
    )
    check(
        Personas.is_unique_building_signature(PersonasData, 'ELASTIC_COUNTERPUNCHER', 'Airfield'),
        'ELASTIC owns Airfield'
    )
    check(
        Personas.is_unique_building_signature(PersonasData, 'OPERATIONAL_OPPORTUNIST', 'SupplyDepot'),
        'OPPORTUNIST owns Depot'
    )
    check(Personas.is_unique_building_signature(PersonasData, 'SIEGE_BREAKER', 'Canteen'), 'SIEGE owns Canteen')

    -- Combined Stage 4 + Stage 6 witness receipts (skip TEST-only witness during witness-free front replay).
    if arg[3] ~= 'front' then
        local w_seen = {}
        local w6 = load_mod('tools/lua/V2_TESTAiStage6.lua', make_env()).create(function(name)
            w_seen[name] = true
            return true
        end)
        w6.on_persona_active({ persona_id = 'OPERATIONAL_OPPORTUNIST' })
        w6.on_structure_built({ Category = 'SupplyDepot' }, 1, true)
        w6.on_habit_observed('fortified_turtling')
        w6.on_support_stack_cap3(19, 2, 1)
        check(w_seen['AI.V2_TEST6_strat_persona_opportunist'] == true, 'witness emits active persona receipt')
        check(
            w_seen['AI.V2_TEST6_strat_persona_signature_pick'] == true,
            'witness emits signature pick receipt'
        )
        check(w_seen['AI.V2_TEST6_strat_habit_observed'] == true, 'witness emits habit observed receipt')
        check(w_seen['AI.V2_TEST6_strat_sup_stack_cap3'] == true, 'witness emits cap=3 stack receipt')
    end
end

test_locked_poles_distinct_and_fair()
test_seeded_prng_variety_and_anti_repeat()
test_decaying_habit_weights_bounds_and_reload()
test_bounded_15pct_fire_margin_and_attack_modifiers()
test_strategic_building_persona_mult_respects_rails()
test_tactical_and_strategic_wrapper_wiring()

local function test_patch17_persona_building_doctrine_dampening()
    local st_b = { persona_id = 'IRON_BASTION', weights = { doctrine_w = 1.20 } }
    local st_o = { persona_id = 'OPERATIONAL_OPPORTUNIST', weights = { doctrine_w = 1.20 } }
    local m_b = Personas.get_strategic_building_mult(PersonasData, st_b, 'SupplyDepot')
    local m_o = Personas.get_strategic_building_mult(PersonasData, st_o, 'SupplyDepot')
    check(m_b < 1.30 and m_o > m_b, 'dampened doctrine_w separates SupplyDepot multipliers below 1.30 cap')
end

test_patch17_persona_building_doctrine_dampening()
print('test_general_personas: PASS')
