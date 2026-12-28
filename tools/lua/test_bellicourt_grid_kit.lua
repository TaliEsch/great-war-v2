-- Offline verification for tools/lua/V2_TESTBellicourtGrid.lua (Bellicourt Held Ground Grid TEST kit).
local harness, check = dofile('tools/lua/harness.lua')
local EngineMocks = assert(dofile('tools/lua/engine_mocks.lua'), 'load engine_mocks')
local loader, sandbox = harness()

local SCRIPT_PATH = arg and arg[1] or 'tools/lua/V2_TESTBellicourtGrid.lua'
local CHOICE_01 = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_01_Continue'
local CHOICE_02 = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue'

local NORTH_Y_SUFFIX = {
    { 7620, '05' },
    { 9220, '04' },
    { -1980, '05' },
    { -380, '04' },
    { -9980, '05' },
    { -8380, '04' },
}

local function has_log(logs, needle)
    for i = 1, #logs do
        if logs[i]:find(needle, 1, true) then
            return true
        end
    end
    return false
end

local function site_mask(x, y)
    if y == 2020 and x >= 3380 and x <= 5300 then
        return 2 ^ 23
    end
    if y == 5220 and x >= 3380 and x <= 5300 then
        return 2 ^ 27
    end
    if y == -8380 and x >= 6740 and x <= 8660 then
        return 2 ^ 24
    end
    return 0
end

local function populate_template_buildings(buildings, human_ref, ai_ref, cfg)
    -- Seed an opponent building at the first site to prove opponent works are never counted.
    buildings[#buildings + 1] = {
        id = 800,
        owner = ai_ref,
        kind = 'FIRING_TRENCH_BASIC_' .. NORTH_Y_SUFFIX[1][2],
        x = 4820,
        y = NORTH_Y_SUFFIX[1][1],
    }
    local count = cfg.template_count or #NORTH_Y_SUFFIX
    for i = 1, count do
        local row = NORTH_Y_SUFFIX[i]
        local owner = (cfg.opponent_sixth and i == 6) and ai_ref or human_ref
        buildings[#buildings + 1] = {
            id = 900 + i,
            owner = owner,
            kind = 'FIRING_TRENCH_BASIC_' .. row[2],
            x = 4820,
            y = row[1],
        }
    end
end

local function make_pg_game(reg_names, buildings, cp_y, cfg, get_supply)
    return {
        Get_Terrain_Region_Name = function(bit)
            return reg_names[bit]
        end,
        Get_Terrain_Region_Bits_At_Location = function(x, y)
            if cfg.bit31_water then
                return -2147483648
            end
            return site_mask(x, y)
        end,
        Get_Player_Currency = get_supply,
        Get_Object_Type_Name = function(o)
            return o.kind or 'FIRING_TRENCH_BASIC'
        end,
        Get_Object_Owner_Player = function(o)
            return o.owner
        end,
        Create_ObjectSet = function()
            return { items = {} }
        end,
        Collect_Objects_By_Classification = function(set, cls)
            if cls == 'Building' then
                for i = 1, #buildings do
                    set.items[#set.items + 1] = buildings[i]
                end
            end
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set.items[i]
            end
        end,
        Is_Object_In_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            if cfg.cp_y_nil and o == cp_y then
                return nil
            end
            return type(o) == 'table' and o.states[st] == true
        end,
    }
end

local function make_v2_engine(logs, vetoes, cache_cbs, cfg)
    local eng = {
        Log = function(level, text)
            check(level == 'INFO', 'INFO level only')
            logs[#logs + 1] = text
            return true
        end,
        Clear_Work_Veto_Circles = function()
            for i = #vetoes, 1, -1 do
                vetoes[i] = nil
            end
            return true
        end,
        Add_Work_Veto_Circle = function(x, y, r, mask)
            if cfg.fail_add_veto then
                return false, 'circle_limit'
            end
            vetoes[#vetoes + 1] = { x = x, y = y, r = r, mask = mask }
            return true, #vetoes
        end,
        Check_Structure_Placement = function(_, _, x, y, _)
            if cfg.illegal_site and cfg.illegal_site[1] == x and cfg.illegal_site[2] == y then
                return false, 'terrain_blocked', 5
            end
            return true, 'ok', 0
        end,
        On_Before_Cache_Tactical = function(cb)
            cache_cbs[#cache_cbs + 1] = cb
            return true
        end,
    }
    if cfg.throw_on_arm_veto then
        eng.Clear_Work_Veto_Circles = nil
        local threw = false
        setmetatable(eng, {
            __index = function(_, key)
                if key == 'Clear_Work_Veto_Circles' and not threw then
                    threw = true
                    error('injected_arm_boom')
                end
                return nil
            end,
        })
    end
    return eng
end

local function opt_or(val, fallback)
    if val ~= nil then
        return val
    end
    return fallback
end

local function make_cps(cfg)
    local cp_x = {
        id = 101,
        name = 'CAPTURE_POINT_GERMAN_01_000',
        team = opt_or(cfg.cp_x_team, 0),
        x = 320,
        y = 400,
        states = {},
    }
    local cp_y = {
        id = cfg.cp_y_same_id and 101 or 102,
        name = 'CAPTURE_POINT_GERMAN_02_000',
        team = opt_or(cfg.cp_y_team, 0),
        x = 4200,
        y = -8380,
        states = cfg.cp_y_marked and { V2_HeldGroundNoBuild = true } or {},
    }
    return cp_x, cp_y, { [cp_x.name] = cp_x, [cp_y.name] = cp_y }
end

local function make_bellicourt_env(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local logs, vetoes, cache_cbs, signals, buildings = {}, {}, {}, {}, {}
    local cp_x, cp_y, objs = make_cps(cfg)
    local reg_names = opt_or(cfg.reg_names, {
        [23] = 'Capturable_Region_German_01',
        [24] = 'Capturable_Region_German_02',
        [27] = 'Capturable_Region_German_Home',
    })
    local human_ref = { id = opt_or(cfg.human_id, 2001) }
    local ai_ref = { id = opt_or(cfg.ai_id, 2002) }
    local supply = opt_or(cfg.supply, 6750)
    local stock_events, timers = 0, {}
    local env = sandbox()
    env.require = function(name)
        check(name == 'MapScripts.V2_BELLICOURT_00', 'loads unmodified Bellicourt script only')
        return true
    end
    env.Get_Is_Campaign = function()
        if cfg.throw_on_snapshot then
            error('injected_snapshot_boom')
        end
        return cfg.campaign == true
    end
    env.Get_Instance_Name = function()
        return cfg.instance or 'V2_BELLICOURT_00'
    end
    env.Is_Player_Human = function(ref)
        if ref == human_ref then
            return cfg.human_is_human ~= false
        end
        return ref == ai_ref and cfg.ai_is_human == true
    end
    env.Get_Object_By_Name = function(n)
        return objs[n]
    end
    env.Is_Object_Valid = function(o)
        return type(o) == 'table' and o.id ~= nil
    end
    env.Get_Object_ID = function(o)
        return type(o) == 'table' and o.id or nil
    end
    env.Get_Object_Name = function(o)
        return type(o) == 'table' and o.name or nil
    end
    env.Get_Capture_Point_Owning_Team = function(o)
        return type(o) == 'table' and o.team or nil
    end
    env.Get_Object_X = function(o)
        return type(o) == 'table' and o.x or nil
    end
    env.Get_Object_Y = function(o)
        return type(o) == 'table' and o.y or nil
    end
    env.Register_Global_Signal = function(sig, fn)
        signals[sig] = fn
        return true
    end
    env.Create_Timer = function()
        return { active = false, stopped = false }
    end
    env.Start_Timer = function(t, rep, sec, fn)
        t.active, t.rep, t.sec, t.fn = true, rep, sec, fn
        timers[#timers + 1] = t
    end
    env.Stop_Timer = function(t)
        if type(t) == 'table' then
            t.active = false
            t.stopped = true
        end
    end
    env.Is_Timer_Active = function(t)
        return type(t) == 'table' and t.active == true
    end
    env.MapData = {
        SideAInfo = { FactionRef = cfg.human_faction or 'Faction2', TeamRef = 0, PlayerRef = human_ref },
        SideBInfo = { FactionRef = cfg.ai_faction or 'Faction1', TeamRef = 1, PlayerRef = ai_ref },
    }
    env.PGGame = make_pg_game(reg_names, buildings, cp_y, cfg, function()
        return supply
    end)
    env.PGServer = {
        Add_Object_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            if not cfg.drop_add_state then
                o.states[st] = true
            end
        end,
        Remove_Object_State = function(o, st)
            EngineMocks.assert_valid_object_state(st)
            o.states[st] = false
        end,
    }
    env.V2Engine = make_v2_engine(logs, vetoes, cache_cbs, cfg)
    env.ServerTacticalStrategicScriptEvent_Handler = function(data)
        stock_events = stock_events + 1
        if type(data) == 'table' and data.ScriptString == CHOICE_01 then
            populate_template_buildings(buildings, human_ref, ai_ref, cfg)
            supply = supply - (cfg.template_debit ~= nil and cfg.template_debit or 12)
        end
        return 'ev_ok'
    end
    env.GamePhaseStarted_Handler = function(data)
        check(type(data) == 'table', 'phase event table')
        return 'phase_ok'
    end
    loader(SCRIPT_PATH, env)
    return {
        env = env,
        logs = logs,
        cp_x = cp_x,
        cp_y = cp_y,
        human_ref = human_ref,
        ai_ref = ai_ref,
        vetoes = vetoes,
        cache_cbs = cache_cbs,
        timers = timers,
        signals = signals,
        stock_events = function()
            return stock_events
        end,
        set_supply = function(v)
            supply = v
        end,
    }
end

local function fire_settle(c)
    local t = assert(c.timers[1], 'settle timer scheduled')
    -- Duplicate active tick must be ignored cleanly.
    t.fn()
    t.active = false
    t.fn()
end

local function test_bellicourt_grid_positive_and_teardown()
    local c = make_bellicourt_env()
    -- Passive before Choice_01_Continue; malformed inputs & Choice_02_Continue forward stock once without arming.
    check(c.env.ServerTacticalStrategicScriptEvent_Handler(nil) == 'ev_ok')
    check(c.env.ServerTacticalStrategicScriptEvent_Handler('bad') == 'ev_ok')
    check(c.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_02 }) == 'ev_ok')
    check(c.stock_events() == 3, 'forwards stock event handler once on malformed and Choice_02 inputs')
    check(c.cp_x.states.V2_HeldGroundNoBuild ~= true, 'passive before Choice_01_Continue')
    check(#c.vetoes == 0, 'zero vetoes before Choice_01_Continue')
    check(c.signals.TrenchObjectCreated == nil, 'no creation observer before template settles')

    -- Accepting Choice_01_Continue forwards once, snapshots 6750, places 6 sections (debit 12), schedules settle.
    check(c.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 }) == 'ev_ok')
    check(c.stock_events() == 4, 'forwards stock event handler once per call')
    check(c.cp_x.states.V2_HeldGroundNoBuild ~= true, 'X stays unmarked while template buys')
    check(#c.vetoes == 0, 'veto stays unarmed while template buys')
    check(c.signals.TrenchObjectCreated == nil, 'no default-template TrenchObjectCreated logged')

    fire_settle(c)
    check(c.cp_x.states.V2_HeldGroundNoBuild == true, 'Village X marked after template settle')
    check(c.cp_y.states.V2_HeldGroundNoBuild ~= true, 'Crossing Y strictly clear')
    check(c.cp_x.team == 0, 'X team untouched')
    check(c.cp_y.team == 0, 'Y team untouched')
    check(#c.vetoes == 1, '1 schema-7 work veto armed')
    check(c.vetoes[1].mask == 8388608, 'veto uses live-discovered German_01 bit 23 (8388608)')
    check(
        has_log(c.logs, 'HG GRID template_begin supply_before=6750 prior_works=0'),
        'logs pre-template snapshot'
    )
    check(
        has_log(
            c.logs,
            'HG GRID template owner_id=2001 matched=6/6'
                .. ' supply_before=6750 supply_after=6738 debit=12 new_player_works=6'
        ),
        'verifies exact 6 player sites, human owner_id=2001, and 12 Supply debit'
    )
    check(
        has_log(c.logs, 'bit=23 mask=8388608 x_state=true crossing_y=clear y_x=4200 y_y=-8380 ai_id=2002'),
        'logs X readback, Y clear, and distinct nonnegative ai_id=2002'
    )
    check(has_log(c.logs, 'name=held_x owner_id=2001 x=4340 y=2020'), 'probes held_x with human owner_id=2001')
    check(
        has_log(c.logs, 'stock_legal=true stock_why=ok stock_err=0 supply=6738'),
        'probes see final 6738 Supply'
    )
    check(
        has_log(c.logs, 'HG GRID stock_probe_summary all_stock_legal=true legal=3 total=3 supply=6738'),
        'summary ok'
    )

    -- Post-settle TrenchObjectCreated witness logs owner_id to distinguish human buy from AI buy.
    c.set_supply(6736)
    c.signals.TrenchObjectCreated({
        Object = { id = 505, owner = c.human_ref, kind = 'FIRING_TRENCH_BASIC', x = 4340, y = 5220 },
    })
    c.signals.TrenchObjectCreated({
        Object = { id = 506, owner = c.ai_ref, kind = 'FIRING_TRENCH_BASIC', x = -4780, y = 7620 },
    })
    check(
        has_log(
            c.logs,
            'HG GRID created id=505 owner_id=2001 type=FIRING_TRENCH_BASIC x=4340 y=5220 mask=134217728 supply=6736'
        ),
        'logs human created trench with owner_id=2001'
    )
    check(has_log(c.logs, 'HG GRID created id=506 owner_id=2002'), 'separates AI trench with owner_id=2002')

    -- Battle start tears down both state and veto cleanly.
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }) == 'phase_ok')
    check(c.cp_x.states.V2_HeldGroundNoBuild == false, 'Begin clears V2_HeldGroundNoBuild')
    check(#c.vetoes == 0, 'Begin clears work veto')
    check(has_log(c.logs, 'HG GRID cleared'), 'Begin logs cleared')
end

local function test_bellicourt_grid_negative_guards()
    local cases = {
        { label = 'campaign', opts = { campaign = true }, stop = 'stop reason=mode', early = true },
        {
            label = 'wrong_instance',
            opts = { instance = 'V2_WAIST_00' },
            stop = 'stop reason=instance',
            early = true,
        },
        {
            label = 'allied_human',
            opts = { human_faction = 'Faction1', ai_faction = 'Faction2' },
            stop = 'stop reason=sides',
            early = true,
        },
        {
            label = 'human_not_human',
            opts = { human_is_human = false },
            stop = 'stop reason=human_check',
            early = true,
        },
        {
            label = 'ai_is_human',
            opts = { ai_is_human = true },
            stop = 'stop reason=human_check',
            early = true,
        },
        { label = 'ai_id_negative', opts = { ai_id = -1 }, stop = 'stop reason=player_id', early = true },
        { label = 'ai_id_same', opts = { ai_id = 2001 }, stop = 'stop reason=player_id', early = true },
        { label = 'missing_site', opts = { template_count = 5 }, stop = 'stop reason=template_verify' },
        { label = 'wrong_debit', opts = { template_debit = 10 }, stop = 'stop reason=template_verify' },
        { label = 'opponent_sixth', opts = { opponent_sixth = true }, stop = 'stop reason=template_verify' },
        { label = 'cp_x_wrong_owner', opts = { cp_x_team = 1 }, stop = 'stop reason=cp_mismatch' },
        { label = 'missing_bit', opts = { reg_names = {} }, stop = 'stop reason=region_bit' },
        { label = 'duplicate_cp', opts = { cp_y_same_id = true }, stop = 'stop reason=duplicate_cp' },
        { label = 'state_readback', opts = { drop_add_state = true }, stop = 'stop reason=state_readback' },
        { label = 'veto_add_fail', opts = { fail_add_veto = true }, stop = 'stop reason=veto_add' },
        { label = 'arm_error', opts = { throw_on_arm_veto = true }, stop = 'stop reason=arm_error' },
        {
            label = 'snapshot_error',
            opts = { throw_on_snapshot = true },
            stop = 'stop reason=snapshot_error',
            early = true,
        },
        { label = 'crossing_y_marked', opts = { cp_y_marked = true }, stop = 'stop reason=crossing_y_state' },
        { label = 'crossing_y_nil', opts = { cp_y_nil = true }, stop = 'stop reason=crossing_y_state' },
        {
            label = 'stock_illegal',
            opts = { illegal_site = { 4340, 2020 } },
            stop = 'stop reason=stock_illegal',
        },
    }
    for i = 1, #cases do
        local spec = cases[i]
        local c = make_bellicourt_env(spec.opts)
        c.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 })
        if not spec.early then
            fire_settle(c)
        end
        check(c.cp_x.states.V2_HeldGroundNoBuild ~= true, spec.label .. ': zero state')
        check(#c.vetoes == 0, spec.label .. ': zero veto')
        check(has_log(c.logs, spec.stop), spec.label .. ': logs ' .. spec.stop)
    end
end

local function test_bellicourt_grid_cache_and_u32_masks()
    -- Cache-time teardown callback must clear state, vetoes, and emit cleared.
    local c = make_bellicourt_env({
        reg_names = { [31] = 'Capturable_Region_German_01' },
        bit31_water = true,
    })
    check(c.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 }) == 'ev_ok')
    fire_settle(c)
    check(c.cp_x.states.V2_HeldGroundNoBuild == true, 'armed with bit-31 region')
    check(#c.vetoes == 1 and c.vetoes[1].mask == 2147483648, 'bit-31 veto mask stays exact uint32')
    check(has_log(c.logs, 'HG GRID veto bit=31 mask=2147483648'), 'formats bit-31 veto mask with %.0f')
    check(has_log(c.logs, 'bit=31 mask=2147483648 x_state=true'), 'formats bit-31 armed mask with %.0f')
    check(has_log(c.logs, 'mask=2147483648 ends=2147483648/2147483648'), 'formats bit-31 probe masks with %.0f')
    c.signals.TrenchObjectCreated({
        Object = { id = 507, owner = c.human_ref, kind = 'FIRING_TRENCH_BASIC', x = 4340, y = 5220 },
    })
    check(
        has_log(
            c.logs,
            'HG GRID created id=507 owner_id=2001 type=FIRING_TRENCH_BASIC x=4340 y=5220 mask=2147483648'
        )
    )
    check(#c.cache_cbs == 1, 'registers one On_Before_Cache_Tactical teardown callback')
    c.cache_cbs[1]()
    check(c.cp_x.states.V2_HeldGroundNoBuild == false, 'cache callback clears V2_HeldGroundNoBuild')
    check(#c.vetoes == 0, 'cache callback clears work veto')
    check(has_log(c.logs, 'HG GRID cleared'), 'cache callback logs cleared')

    -- Veto add failure must roll back the previously applied state explicitly (false, not nil).
    local vf = make_bellicourt_env({ fail_add_veto = true })
    vf.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 })
    fire_settle(vf)
    check(vf.cp_x.states.V2_HeldGroundNoBuild == false, 'veto_add failure rolls back state via teardown')
    check(has_log(vf.logs, 'HG GRID stop reason=veto_add need=true got=circle_limit'), 'logs veto_add stop')
    check(has_log(vf.logs, 'HG GRID cleared'), 'veto_add failure emits cleared')

    -- Unexpected arm error after state set must emit arm_error and roll back state via teardown.
    local ae = make_bellicourt_env({ throw_on_arm_veto = true })
    ae.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 })
    fire_settle(ae)
    check(ae.cp_x.states.V2_HeldGroundNoBuild == false, 'arm_error rolls back state via teardown')
    check(has_log(ae.logs, 'HG GRID stop reason=arm_error need=ok'), 'logs arm_error stop')
    check(has_log(ae.logs, 'HG GRID cleared'), 'arm_error emits cleared')

    -- Unexpected snapshot error still forwards stock once and schedules zero settle timer.
    local se = make_bellicourt_env({ throw_on_snapshot = true })
    check(se.env.ServerTacticalStrategicScriptEvent_Handler({ ScriptString = CHOICE_01 }) == 'ev_ok')
    check(se.stock_events() == 1, 'snapshot_error still forwards stock event handler once')
    check(#se.timers == 0, 'snapshot_error schedules no settle timer')
    check(has_log(se.logs, 'HG GRID stop reason=snapshot_error need=ok'), 'logs snapshot_error stop')
end

test_bellicourt_grid_positive_and_teardown()
test_bellicourt_grid_negative_guards()
test_bellicourt_grid_cache_and_u32_masks()
print('test_bellicourt_grid_kit: PASS')
