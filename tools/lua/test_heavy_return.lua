-- Offline verification for tools/lua/V2_TESTHeavyReturn.lua (route 40:2 campaign Heavy Precision recording).
-- Usage: lua5.1 tools/lua/test_heavy_return.lua [EXTRACTED_LUA_ROOT/]
-- Exercises real V2_FirstField, V2_MarchRules, Survey, V2_Scars, V2_Front_Standing, and V2_TESTHeavyReturn
-- with host/engine doubles only (zero live game access, zero activation, synthetic coordinates only).
local cli_arg = type(arg) == 'table' and arg or {}
local extracted_root = (type(cli_arg[1]) == 'string' and #cli_arg[1] > 0) and cli_arg[1] or nil
local lua_root = extracted_root or 'mod/Data/luaversions/current/lua/'
if lua_root:sub(-1) ~= '/' then
    lua_root = lua_root .. '/'
end

local HEAVY_TYPE = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT'
local PRE_TYPE = 'PREBATTLE_ARTILLERY_BOMBARDMENT_EXPLOSION_SPELL_OBJECT'
local SUPPRESS_TYPE = 'SUPPRESSION_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT'
local ROLLING_TYPE = 'ARTILLERY_ROLLING_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT'
local MORTAR_TYPE = 'MORTAR_BRITISH_EXPLOSION_SPELL_OBJECT'
local AIR_TYPE = 'AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT'
local RETICLE_TYPE = 'ARTILLERY_AREA_BARRAGE_TARGET_LOCATION_SPELL_OBJECT'
local RECON_TYPE = 'RECON_MISSION_FOW_REVEAL_SPELL_OBJECT'

local function check(ok, msg)
    if not ok then
        error('FAIL: ' .. tostring(msg), 2)
    end
end

local function has_log(logs, needle)
    for i = 1, #logs do
        if logs[i]:find(needle, 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function count_logs(logs, needle)
    local n = 0
    for i = 1, #logs do
        if logs[i]:find(needle, 1, true) ~= nil then
            n = n + 1
        end
    end
    return n
end

local function load_in_env(path, env)
    local chunk = assert(loadfile(path), 'cannot load ' .. tostring(path))
    setfenv(chunk, env)
    return chunk()
end

local function resolve_module_path(name)
    local rel = name:gsub('%.', '/') .. '.lua'
    if extracted_root then
        return lua_root .. rel
    end
    if name == 'MapScripts.V2_TESTHeavyReturn' then
        return 'tools/lua/V2_TESTHeavyReturn.lua'
    end
    if name == 'MapScripts.V2_FirstField' or name == 'MapScripts.V2_MarchRules' then
        return 'tools/lua/return/' .. name:match('[^.]+$') .. '.lua'
    end
    return lua_root .. rel
end

local function patch_loaded_module(name, mod, env, cfg)
    if name == 'V2.Config' then
        if extracted_root then
            check(mod.enabled == true, 'extracted V2.Config enabled')
        else
            mod.enabled = true
        end
        return mod
    end
    if not extracted_root and name == 'V2.Mechanics.depthData' then
        local apply = load_in_env(lua_root .. 'V2/Mechanics/V2_CampaignFields.lua', env)
        mod = apply(mod)
    end
    if name == 'V2.Mechanics.depthData' and type(cfg.mutate_depth) == 'function' then
        cfg.mutate_depth(mod)
    end
    if name == 'V2.Survey' and cfg.break_locate == 'error' then
        return {
            open = mod.open,
            locate = function()
                error('unconfirmed field')
            end,
        }
    end
    return mod
end

local function make_loader(env, opts)
    local cfg = type(opts) == 'table' and opts or {}
    return function(name)
        if
            name == 'MapScripts.FAR_20x22_MAP_03'
            or name == 'MapScripts.V2_Ground_Frost'
            or name == 'MapScripts.V2_Handover'
        then
            return true
        end
        local mod = load_in_env(resolve_module_path(name), env)
        return patch_loaded_module(name, mod, env, cfg)
    end
end

local function make_kv_store(max_slots)
    local store = {}
    local cap = max_slots or 32
    local function count_keys()
        local n = 0
        for _ in pairs(store) do
            n = n + 1
        end
        return n
    end
    return {
        data = store,
        count = count_keys,
        get = function(k)
            return store[k]
        end,
        set = function(k, v)
            if store[k] == nil and count_keys() >= cap then
                return nil, 'ERR_KV_FULL'
            end
            store[k] = v
            return true
        end,
        del = function(k)
            local existed = store[k] ~= nil
            store[k] = nil
            return existed
        end,
    }
end

local function make_base_sandbox()
    return {
        assert = assert,
        error = error,
        ipairs = ipairs,
        next = next,
        pairs = pairs,
        pcall = pcall,
        select = select,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        unpack = unpack,
        xpcall = xpcall,
        math = math,
        string = string,
        table = table,
        print = function() end,
    }
end

local function make_spell_api(state)
    return {
        Create_ObjectSet = function()
            return state.spells
        end,
        Collect_Objects_By_Classification = function(set, kind)
            check(set == state.spells and kind == 'SpellObject', 'SpellObject collection')
            return true
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
        Is_Object_Valid = function(obj)
            return obj.invalid ~= true
        end,
        Get_Object_ID = function(obj)
            return obj.id
        end,
        Get_Object_Type_Name = function(obj)
            return obj.kind
        end,
        Get_Object_X = function(obj)
            if obj.no_pos then
                error('nonspatial X read')
            end
            return obj.x
        end,
        Get_Object_Y = function(obj)
            if obj.no_pos then
                error('nonspatial Y read')
            end
            return obj.y
        end,
        Get_Player_Faction = function(p)
            return p.faction
        end,
        Get_Object_By_Name = function()
            return nil
        end,
        Is_Object_In_State = function()
            return false
        end,
        Get_Object_Owner_Player = function(obj)
            return obj.owner
        end,
        Get_Object_Facing = function()
            return 0
        end,
    }
end

local function make_timer_hooks(cfg, state)
    local function create_t()
        if cfg.create_nil then
            return nil
        end
        local handle = { id = #state.timers + 1, stopped = false, active = false }
        state.timers[#state.timers + 1] = handle
        return handle
    end
    local function start_t(handle, repeating, seconds, cb)
        check(repeating == true and seconds == 1, '1.0s repeating timer')
        if cfg.start_error then
            error('timer start fault')
        end
        handle.active = true
        handle.cb = cb
        state.timer_starts = state.timer_starts + 1
    end
    local function stop_t(handle)
        handle.active = false
        handle.stopped = true
        state.timer_stops = state.timer_stops + 1
    end
    return create_t, start_t, stop_t
end

local function make_v2_engine(cfg, kv, state)
    return {
        Log = function(level, text)
            check(level == 'INFO', 'INFO level log')
            state.logs[#state.logs + 1] = text
            return true
        end,
        KV_Get = function(k)
            if (cfg.kv_err or state.kv_err) and k == 'df.in' then
                return nil, 'ERR_KV_LOCKED'
            end
            return kv.get(k)
        end,
        KV_Set = function(k, v)
            return kv.set(k, v)
        end,
        KV_Del = function(k)
            return kv.del(k)
        end,
        On_Before_Cache_Tactical = function(cb)
            state.cache_cb = cb
            return true
        end,
        Get_Object_Health = function()
            return 100, 100
        end,
        Get_Trench_Links = function()
            return {}
        end,
        Get_Trench_Occupied = function()
            return false
        end,
    }
end

local function configure_pg_and_campaign(env, cfg)
    if cfg.pg_nil then
        env.PG = nil
    elseif cfg.pg_value ~= nil then
        env.PG = cfg.pg_value
    else
        env.PG = { IsLoad = cfg.is_load == true }
    end
    if not cfg.missing_campaign_fn then
        env.Get_Is_Campaign = function()
            return cfg.campaign ~= false
        end
    end
end

local function make_tactical_env(cfg, kv, state)
    local p1 = { id = 1, faction = 'Faction1' }
    local p2 = { id = 2, faction = 'Faction2' }
    local env = make_base_sandbox()
    configure_pg_and_campaign(env, cfg)
    env.MapData = { SideAInfo = { PlayerRef = p1 }, SideBInfo = { PlayerRef = p2 } }
    env.Get_Is_Human_Attacker = function()
        return cfg.attacking ~= false
    end
    env.Get_Instance_Name = function()
        return cfg.instance or 'V2_PERONNE_D1_HARDECOURT_1916'
    end
    env.Is_Player_Human = function(p)
        return p == p1
    end
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return cfg.region or 40
        end,
        Get_Current_Front_Age = function()
            return cfg.age or 20
        end,
        Get_Current_Front_Battle_Count = function()
            return cfg.previous or 0
        end,
    }
    env.PGGame = make_spell_api(state)
    env.Create_Timer, env.Start_Timer, env.Stop_Timer = make_timer_hooks(cfg, state)
    env.FillTrenchDataByInstance = function() end
    env.GamePhaseStarted_Handler = function(data)
        return data.PhaseName
    end
    env.SetObjectiveText = function(...)
        return ...
    end
    env.CTrenchPauseTimer = function(...)
        return ...
    end
    env.V2Engine = make_v2_engine(cfg, kv, state)
    env.require = make_loader(env, cfg)
    return env
end

local function make_hg_stub(kv, state)
    return function(hg_spec)
        return {
            peek = function() end,
            on_objective = function() end,
            on_tick = function() end,
            on_phase = function(name)
                if name == 'GAME_PHASE_TACTICAL_BATTLE' and type(hg_spec.register_cache) == 'function' then
                    hg_spec.register_cache(function()
                        state.cache_order[#state.cache_order + 1] = 'survey_hg'
                        kv.set('df.hg.40.2', 'HG_OK')
                        return 'survey_ret'
                    end)
                end
            end,
            wrap_cache = function(reg_fn)
                return reg_fn
            end,
        }
    end
end

local function make_survey_drain_helper(env, rules_with_heavy, kv)
    return function()
        local r_env = rules_with_heavy(env.V2Engine)
        local survey = env.require('V2.Survey')
        local host = {
            link = env.V2Engine,
            field = function()
                return {
                    fresh = true,
                    campaign = true,
                    confirmed = true,
                    instance = 'V2_PERONNE_D1_HARDECOURT_1916',
                    region = 40,
                    depth = 2,
                    year = 1916,
                    previous = 0,
                    age = 20,
                    attacker = 'Faction1_Strategic',
                    defender = 'Faction2_Strategic',
                }
            end,
            trim = function() end,
            census = function()
                return {
                    instance = 'V2_PERONNE_D1_HARDECOURT_1916',
                    region = 40,
                    depth = 2,
                    age = 20,
                    previous = 0,
                    count = 0,
                    rows = {},
                }
            end,
        }
        survey.open(r_env, host)
        check(kv.data['df.in'] == nil, 'Survey.open consumed and deleted df.in')
    end
end

local function build_tactical_harness(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local kv = cfg.kv or make_kv_store(32)
    if cfg.ticket ~= false then
        kv.data['df.in'] = cfg.ticket or 'DF_2_3'
    end
    ---@type table?
    local sc_ctrl = nil
    local state = {
        logs = {},
        kv = kv,
        kv_err = false,
        spells = {},
        timers = {},
        timer_starts = 0,
        timer_stops = 0,
        cache_cb = nil,
        cache_order = {},
    }
    local env = make_tactical_env(cfg, kv, state)
    local heavy = env.require('MapScripts.V2_TESTHeavyReturn')
    local march_rules = env.require('MapScripts.V2_MarchRules')
    local function rules_with_heavy(link)
        local r_env = march_rules(link)
        if not extracted_root then
            heavy.install(r_env)
        end
        return r_env
    end
    local bind = env.require('MapScripts.V2_FirstField')
    local attach_arg = nil
    if not cfg.omit_attach then
        attach_arg = function(spec)
            local ctrl = heavy.attach(spec)
            sc_ctrl = ctrl
            return ctrl
        end
    end
    bind(function() end, rules_with_heavy, nil, nil, make_hg_stub(kv, state), attach_arg)

    function state.phase(name)
        return env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name })
    end
    function state.fire_tick()
        local active = state.timers[#state.timers]
        check(active and active.cb, 'missing timer callback')
        active.cb()
    end
    function state.peek()
        if type(sc_ctrl) ~= 'table' or type(sc_ctrl.peek) ~= 'function' then
            check(false, 'missing scars controller')
            return nil
        end
        return sc_ctrl.peek()
    end
    state.drain_survey = make_survey_drain_helper(env, rules_with_heavy, kv)
    state.env = env
    state.heavy = heavy
    state.rules_with_heavy = rules_with_heavy
    return state
end

local function test_install_contract()
    local s = build_tactical_harness({ omit_attach = true })
    local r_env = s.rules_with_heavy(s.env.V2Engine)
    check(type(r_env.scars) == 'table' and r_env.scars.id == 'scars', 'install attaches env.scars')
    check(type(r_env.scarsData) == 'table' and r_env.scarsData.version == 1, 'install attaches scarsData')
    check(type(r_env.scars_rt) == 'table' and r_env.scars_rt.module == 'V2_Scars', 'install attaches scars_rt')
    local ret = s.heavy.install(r_env)
    check(ret == r_env, 'install mutates env in-place and returns env')
    check(not pcall(s.heavy.install, nil), 'install rejects nil env')
    check(not pcall(s.heavy.install, {}), 'install rejects env without log')
    if extracted_root then
        local captured_scars, install_err = nil, nil
        local env = make_base_sandbox()
        env.print = function(msg)
            install_err = tostring(msg)
        end
        env.ServerTacticalStrategicScriptEvent_Handler = function(...)
            return ...
        end
        env.MainObjectiveTimerComplete = function(...)
            return ...
        end
        env.Main_Load = function(...)
            return ...
        end
        env.GamePhaseStarted_Handler = function(...)
            return ...
        end
        env.V2Engine = {
            Remove_Structure = function()
                return true
            end,
            Get_Native_Recreate_Suppressed = function()
                return false
            end,
        }
        env.require = function(name)
            if name == 'MapScripts.V2_FirstField' then
                return function(_, _, _, _, _, scars_arg)
                    captured_scars = scars_arg
                    return function()
                        return false
                    end
                end
            end
            return load_in_env(resolve_module_path(name), env)
        end
        env.require('MapScripts.V2_MarchOrders')
        check(install_err == nil, 'MarchOrders install: ' .. tostring(install_err))
        check(type(captured_scars) == 'function', 'extracted V2_MarchOrders passes arg 6 attach')
    end
end

local function run_sample_ticks(s)
    -- Tick 1: 2 Heavy Precision shells + 3 real non-Heavy ground allowlist types (filtered)
    -- + prebattle/reticle/recon ignores + airburst + positionless ENVIRONMENTSPELLOBJECT.
    s.spells = {
        { id = 9001, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true },
        { id = 9002, kind = RETICLE_TYPE, no_pos = true },
        { id = 9003, kind = RECON_TYPE, no_pos = true },
        { id = 9004, kind = PRE_TYPE, no_pos = true },
        { id = 9005, kind = SUPPRESS_TYPE, no_pos = true },
        { id = 9006, kind = ROLLING_TYPE, no_pos = true },
        { id = 9007, kind = MORTAR_TYPE, no_pos = true },
        { id = 9008, kind = AIR_TYPE, x = 200, y = 200 },
        { id = 5001, kind = HEAVY_TYPE, x = -1200, y = 1400 },
        { id = 5002, kind = HEAVY_TYPE, x = -1050, y = 1520 },
    }
    s.fire_tick()

    -- Tick 2: 1-tick dip where shell 5002 disappears transiently while 5001 stays live.
    s.spells = {
        { id = 9001, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true },
        { id = 5001, kind = HEAVY_TYPE, x = -1200, y = 1400 },
    }
    s.fire_tick()

    -- Tick 3: 5002 reappears at same position alongside new shell 5003.
    s.spells = {
        { id = 9001, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true },
        { id = 5001, kind = HEAVY_TYPE, x = -1200, y = 1400 },
        { id = 5002, kind = HEAVY_TYPE, x = -1050, y = 1520 },
        { id = 5003, kind = HEAVY_TYPE, x = -900, y = 1650 },
    }
    s.fire_tick()
end

local function verify_strategic_roundtrip(s, kv, orig_set, prior_ticket, next_ticket)
    local strat_env = s.rules_with_heavy(s.env.V2Engine)
    local strat_link = {
        Log = s.env.V2Engine.Log,
        KV_Get = kv.get,
        KV_Set = orig_set,
        KV_Del = kv.del,
        clear = function()
            return true
        end,
        rule = function()
            return true
        end,
    }
    local book_before = strat_env.ground.open(strat_env, nil).save()
    local saved_v3 = {
        version = 3,
        ticket = prior_ticket,
        book = book_before,
        held_ground = { version = 1 },
    }
    local scars_book = strat_env.scars_rt.standing_resume(
        strat_env,
        strat_link,
        saved_v3,
        prior_ticket,
        next_ticket,
        { region = 40, depth = 2 },
        'return'
    )
    check(kv.data['df.sc.end'] == nil, 'standing_resume deletes df.sc.end')
    check(type(scars_book) == 'table', 'standing_resume stores scars book cleanly from nil saved.scars')
    local decoded = strat_env.scars.open_book(scars_book, strat_env.scarsData)
    local stored = strat_env.scars.resolve_field(decoded, 40, 2)
    check(stored ~= nil and stored.frame == 'standard' and next(stored.cells) ~= nil, '40:2 saved')

    -- Separate next-arm capacity proof: df.sc.b1 published cleanly while preserving >= 8 spare KV slots.
    local buckets = strat_env.scars_rt.standing_publish(strat_env, strat_link, next_ticket, scars_book)
    check(buckets == 1 and type(kv.data['df.sc.b1']) == 'string', 'next arm publishes df.sc.b1')
    check((32 - kv.count()) >= 8, 'preserves >= 8 spare KV slots')
end

local function test_40_2_peek_consume_prebattle_roundtrip()
    -- Real V2_FirstField.lua:402 -> Survey.lua:89 sequence: sc.peek() retains DF_2_3 BEFORE
    -- Survey.open consumes (deletes) df.in, then PRE_BATTLE opens 40:2 using the drained ticket.
    local kv = make_kv_store(32)
    local s = build_tactical_harness({ kv = kv, ticket = 'DF_2_3' })
    check(s.peek() == 'DF_2_3', 'early sc.peek() captures canonical DF_2_3')
    s.drain_survey()
    check(kv.data['df.in'] == nil, 'df.in drained before PRE_BATTLE')

    s.phase('PRE_BATTLE')
    s.env.SetObjectiveText('obj')
    check(
        has_log(
            s.logs,
            'HEAVY_RETURN open region=40 depth=2 instance=V2_PERONNE_D1_HARDECOURT_1916'
                .. ' frame=standard route_frame=standard early=nil ticket=DF_2_3'
        ),
        'G1 open receipt after natural Survey drain with explicit route_frame and frame=standard'
    )
    check(s.timer_starts == 0, 'timer stays stopped during PRE_BATTLE')

    s.phase('BATTLE')
    check(s.timer_starts == 1, '1.0s timer starts exactly once at BATTLE')
    check(has_log(s.logs, 'HEAVY_RETURN timer start period=1'), 'G3 timer start receipt')
    run_sample_ticks(s)

    -- POST_BATTLE stops timer; any stray tick afterward must not scan.
    s.phase('POST_BATTLE')
    check(s.timer_stops == 1, 'timer stops cleanly on POST_BATTLE')
    check(has_log(s.logs, 'HEAVY_RETURN timer stop reason=phase ticks=3'), 'G3 timer stop receipt')
    s.spells = { { id = 5099, kind = HEAVY_TYPE, x = 400, y = 400 } }
    s.fire_tick()
    check(not has_log(s.logs, 'x=400.00 y=400.00'), 'post-stop timer tick ignored')

    -- G4 wrap_cache ordering: Survey/HG runs BEFORE scars writes df.sc.end.
    local orig_set = kv.set
    kv.set = function(k, v)
        if k == 'df.sc.end' then
            check(s.cache_order[1] == 'survey_hg' and kv.data['df.hg.40.2'] == 'HG_OK', 'HG before df.sc.end')
            s.cache_order[#s.cache_order + 1] = 'scars_end'
        end
        return orig_set(k, v)
    end
    check(type(s.cache_cb) == 'function', 'cache callback registered')
    check(s.cache_cb() == 'survey_ret', 'wrap_cache preserves Survey/HG return value')
    check(s.cache_order[1] == 'survey_hg' and s.cache_order[2] == 'scars_end', 'strict close ordering')
    check(type(kv.data['df.sc.end']) == 'string', 'ticket-signed df.sc.end written')
    check(has_log(s.logs, 'HEAVY_RETURN impact n=1 tick=1 x=-1200.00 y=1400.00 w=4'), 'hit 1 logged')
    check(has_log(s.logs, 'HEAVY_RETURN impact n=2 tick=1 x=-1050.00 y=1520.00 w=4'), 'hit 2 logged')
    check(has_log(s.logs, 'tick=3 x=-900.00 y=1650.00 w=4'), 'hit 3 over time logged')
    check(has_log(s.logs, 'HEAVY_RETURN close region=40 depth=2 scans=3 '), 'G4 close scans=3')
    check(
        has_log(s.logs, 'failed=0 truncated=0 airburst=1 filtered_ground=3 env_seen=3 ignored_seen=3'),
        'G3 filter/env/ignore counts'
    )
    check(
        has_log(s.logs, 'dips_seen=1 dips_collapsed=1 impacts=3 cells=1 end_written=1 ticket=DF_2_3'),
        'dips, impacts, cells, and write'
    )
    check(has_log(s.logs, 'Scars close 40:2 cells=1 impacts=3 '), 'Scars close matches cells and impacts')

    -- Strict two-generation deduplication verification (merged #1127).
    local scars_rt = s.env.require('V2.V2_Scars')
    local probe_tracker = scars_rt.new_impact_tracker()
    check(type(probe_tracker.previous) == 'table', 'merged two-gen tracker required')
    check(
        has_log(s.logs, 'recorded=3 ') and has_log(s.logs, 'dips_collapsed=1 '),
        'two-gen collapses 1-tick dip'
    )
    verify_strategic_roundtrip(s, kv, orig_set, 'DF_2_3', 'DF_2_4')
end

local function test_40_2_prebattle_before_peek_order()
    -- Custom-map 40:2 first-visit order: PRE_BATTLE runs before SetObjectiveText peek and Survey drain.
    local kv = make_kv_store(32)
    local s = build_tactical_harness({ kv = kv, ticket = 'DF_2_30' })
    s.phase('PRE_BATTLE')
    s.env.SetObjectiveText('obj')
    s.drain_survey()
    check(kv.data['df.in'] == nil, 'df.in drained after PRE_BATTLE and SetObjectiveText')
    s.phase('BATTLE')
    s.spells = { { id = 5101, kind = HEAVY_TYPE, x = -800, y = 1200 } }
    s.fire_tick()
    s.phase('POST_BATTLE')
    check(s.cache_cb() == 'survey_ret', 'first-visit wrap_cache forwards return')
    check(has_log(s.logs, 'HEAVY_RETURN impact n=1 tick=1 x=-800.00 y=1200.00 w=4'), 'first-visit hit')
    check(
        has_log(s.logs, 'recorded=1 ') and has_log(s.logs, 'impacts=1 cells=1 end_written=1 ticket=DF_2_30'),
        'first-visit close with exact impacts and cells'
    )
    check(has_log(s.logs, 'Scars close 40:2 cells=1 impacts=1 '), 'first-visit Scars close matches')
end

local function assert_silent_noop(label, opts, before_prebattle)
    local s = build_tactical_harness(opts)
    if type(before_prebattle) == 'function' then
        before_prebattle(s)
    end
    s.phase('PRE_BATTLE')
    s.env.SetObjectiveText('obj')
    s.phase('BATTLE')
    s.spells = { { id = 7001, kind = HEAVY_TYPE, x = -500, y = 500 } }
    s.phase('POST_BATTLE')
    if type(s.cache_cb) == 'function' then
        check(s.cache_cb() == 'survey_ret', label .. ': wrap_cache forwards Survey/HG return')
    end
    check(s.timer_starts == 0 and s.timer_stops == 0, label .. ': zero timers started/stopped')
    check(s.kv.data['df.sc.end'] == nil, label .. ': zero df.sc.end written')
    check(count_logs(s.logs, 'HEAVY_RETURN') == 0, label .. ': zero HEAVY_RETURN logs')
    check(count_logs(s.logs, 'Scars ') == 0, label .. ': zero Scars logs')
end

local function test_silent_noop_matrix()
    -- 40:1 Peronne D0 Approach MUST be excluded even with canonical DF_2_5 ticket and frame=standard.
    assert_silent_noop('exclude_40_1_approach', {
        region = 40,
        instance = 'V2_PERONNE_D0_APPROACH_1916',
        ticket = 'DF_2_5',
    })
    -- Other valid mapped custom field (Verdun 19:2) MUST be excluded.
    assert_silent_noop('exclude_19_2_verdun', {
        region = 19,
        instance = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916',
        ticket = 'DF_2_6',
    })
    assert_silent_noop('missing_ticket', { ticket = false })
    assert_silent_noop('drained_without_prior_peek', { ticket = 'DF_2_7' }, function(s)
        s.drain_survey()
    end)
    assert_silent_noop('noncanonical_ticket', { ticket = 'T40_2_LIVE' }, function(s)
        check(s.peek() == nil, 'noncanonical ticket refused at peek')
        s.kv.data['df.in'] = nil
    end)
    assert_silent_noop('zero_vm_ticket', { ticket = 'DF_0_1' })
    assert_silent_noop('zero_serial_ticket', { ticket = 'DF_2_0' })
    assert_silent_noop('over_max_round_ticket', { ticket = 'DF_2_10001' })
    assert_silent_noop('malformed_ticket', { ticket = 'bad ticket!' })
    assert_silent_noop('changed_ticket_after_peek', { ticket = 'DF_2_8' }, function(s)
        check(s.peek() == 'DF_2_8', 'first peek valid')
        s.kv.data['df.in'] = 'DF_2_9'
    end)
    assert_silent_noop('kv_read_error', { kv_err = true })
    assert_silent_noop('unreadable_after_valid_peek', { ticket = 'DF_2_10' }, function(s)
        check(s.peek() == 'DF_2_10', 'first peek valid before fault')
        s.kv_err = true
    end)
    assert_silent_noop('reload_guard', { is_load = true })
    assert_silent_noop('uncertain_load_pg_nil', { pg_nil = true })
    assert_silent_noop('uncertain_load_nonbool', { pg_value = { IsLoad = 'maybe' } })
    assert_silent_noop('missing_get_is_campaign', { missing_campaign_fn = true })
    assert_silent_noop('skirmish_guard', { campaign = false })
    assert_silent_noop('missing_route_frame', {
        mutate_depth = function(d)
            d.routes[40].frame = nil
        end,
    })
    assert_silent_noop('wrong_route_frame', {
        mutate_depth = function(d)
            d.routes[40].frame = 'wide'
        end,
    })
    assert_silent_noop('unconfirmed_locate', { break_locate = 'error' })

    -- Direct attach() check: missing or non-boolean is_load function MUST fail closed.
    local s = build_tactical_harness({ omit_attach = true, ticket = 'DF_2_11' })
    local r_env = s.rules_with_heavy(s.env.V2Engine)
    for _, bad_load in ipairs({
        false,
        function()
            return nil
        end,
    }) do
        local ctrl = s.heavy.attach({
            bridge = function()
                return s.env.V2Engine, s.env.PGGame
            end,
            env = function()
                return r_env
            end,
            locate = function()
                return function()
                    return {
                        ordinary = true,
                        region = 40,
                        depth = 2,
                        instance = 'V2_PERONNE_D1_HARDECOURT_1916',
                        frame = 'standard',
                    }
                end
            end,
            is_load = bad_load or nil,
        })
        check(ctrl.peek() == nil, 'uncertain is_load refused at peek')
        ctrl.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
        ctrl.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
        check(ctrl.stats().opened == false, 'uncertain is_load never opens')
    end
end

local function test_timer_failures_and_scan_faults()
    local a = build_tactical_harness({ create_nil = true, ticket = 'DF_2_20' })
    check(a.peek() == 'DF_2_20', 'peek before drain')
    a.drain_survey()
    a.phase('PRE_BATTLE')
    a.phase('BATTLE')
    check(a.timer_starts == 0 and has_log(a.logs, 'HEAVY_RETURN timer fail reason=create'), 'create_nil')
    a.cache_cb()
    check(has_log(a.logs, 'HEAVY_RETURN close region=40 depth=2 scans=0 recorded=0'), 'clean close create_nil')

    local b = build_tactical_harness({ start_error = true, ticket = 'DF_2_21' })
    b.phase('PRE_BATTLE')
    b.phase('BATTLE')
    check(b.timer_stops == 1 and has_log(b.logs, 'HEAVY_RETURN timer fail reason=start'), 'start_error stops')

    local c = build_tactical_harness({ ticket = 'DF_2_22' })
    c.phase('PRE_BATTLE')
    c.phase('BATTLE')
    -- Tick 1: non-Heavy spells precede a NaN-X Heavy shell -> failed_reads=1, partial counts discarded.
    c.spells = {
        { id = 6000, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true },
        { id = 6002, kind = SUPPRESS_TYPE, no_pos = true },
        { id = 6003, kind = RECON_TYPE, no_pos = true },
        { id = 6001, kind = HEAVY_TYPE, x = 0 / 0, y = 10 },
    }
    c.fire_tick()
    c.spells = {}
    for i = 1, 129 do
        c.spells[i] = { id = 8000 + i, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true }
    end
    c.fire_tick()
    c.cache_cb()
    c.phase('POST_BATTLE')
    check(c.timer_stops == 1, 'exact single stop on battle-phase cache close')
    check(has_log(c.logs, 'HEAVY_RETURN timer stop reason=close ticks=2'), 'close stop reason')
    check(
        has_log(
            c.logs,
            'failed=1 truncated=1 airburst=0 filtered_ground=0 env_seen=0 ignored_seen=0'
                .. ' dips_seen=0 dips_collapsed=0 impacts=0 cells=0'
        ),
        'aborted and truncated ticks discard partial counts'
    )
end

test_install_contract()
test_40_2_peek_consume_prebattle_roundtrip()
test_40_2_prebattle_before_peek_order()
test_silent_noop_matrix()
test_timer_failures_and_scan_faults()
print('test_heavy_return: PASS')
