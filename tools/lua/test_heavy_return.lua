-- Offline verification for tools/lua/V2_TESTHeavyReturn.lua (route 40:2 Hardecourt and 38:1 Pimprez).
-- Usage: lua5.1 tools/lua/test_heavy_return.lua [EXTRACTED_LUA_ROOT/ [hardecourt|pimprez|all]]
-- Exercises real V2_FirstField, V2_MarchRules, Survey, V2_Scars, V2_Front_Standing, and V2_TESTHeavyReturn
-- with host/engine doubles only (zero live game access, zero activation, synthetic coordinates only).
local function resolve_cli()
    local cli_arg = type(arg) == 'table' and arg or {}
    local ext = (type(cli_arg[1]) == 'string' and #cli_arg[1] > 0) and cli_arg[1] or nil
    local root = ext or 'mod/Data/luaversions/current/lua/'
    if root:sub(-1) ~= '/' then
        root = root .. '/'
    end
    local mode = (type(cli_arg[2]) == 'string' and #cli_arg[2] > 0) and cli_arg[2]
        or (ext and 'hardecourt' or 'all')
    return ext, root, mode
end

local extracted_root, lua_root, test_mode = resolve_cli()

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
            check(type(text) == 'string' and #text <= 512, 'V2Engine.Log <= 512B ABI cap')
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

local function resolve_cfg(opts)
    local cfg = {}
    if type(opts) == 'table' then
        for k, v in pairs(opts) do
            cfg[k] = v
        end
    end
    local pimprez = cfg.profile == 'pimprez'
    if cfg.region == nil then
        cfg.region = pimprez and 38 or 40
    end
    if cfg.depth == nil then
        cfg.depth = pimprez and 1 or 2
    end
    if cfg.instance == nil then
        cfg.instance = pimprez and 'V2_NOYON_D0_PIMPREZ_1916' or 'V2_PERONNE_D1_HARDECOURT_1916'
    end
    return cfg
end

---@param heavy any
---@param profile string?
---@param spec table
---@return table
local function attach_heavy_profile(heavy, profile, spec)
    check(type(heavy) == 'table', 'expected heavy adapter table')
    if profile == 'pimprez' then
        return heavy.attach_pimprez(spec)
    end
    return heavy.attach(spec)
end

local function make_hg_stub(kv, state, cfg)
    local hg_key = 'df.hg.' .. tostring(cfg.region) .. '.' .. tostring(cfg.depth)
    return function(hg_spec)
        return {
            peek = function() end,
            on_objective = function() end,
            on_tick = function() end,
            on_phase = function(name)
                if name == 'GAME_PHASE_TACTICAL_BATTLE' and type(hg_spec.register_cache) == 'function' then
                    hg_spec.register_cache(function()
                        state.cache_order[#state.cache_order + 1] = 'survey_hg'
                        kv.set(hg_key, 'HG_OK')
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

local function make_survey_drain_helper(env, rules_with_heavy, kv, cfg)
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
                    instance = cfg.instance,
                    region = cfg.region,
                    depth = cfg.depth,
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
                    instance = cfg.instance,
                    region = cfg.region,
                    depth = cfg.depth,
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
    local cfg = resolve_cfg(opts)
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
            if cfg.visual_hooks ~= nil then
                spec.visual_hooks = cfg.visual_hooks
            end
            local ctrl = attach_heavy_profile(heavy, cfg.profile, spec)
            sc_ctrl = ctrl
            return ctrl
        end
    end
    bind(function() end, rules_with_heavy, nil, nil, make_hg_stub(kv, state, cfg), attach_arg)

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
    state.drain_survey = make_survey_drain_helper(env, rules_with_heavy, kv, cfg)
    state.env = env
    state.heavy = heavy
    state.rules_with_heavy = rules_with_heavy
    return state
end

local function make_direct_attach_spec(h, r_env, field, is_load)
    return {
        bridge = function()
            return h.env.V2Engine, h.env.PGGame
        end,
        env = function()
            return r_env
        end,
        locate = function()
            return function()
                return field
            end
        end,
        is_load = is_load,
    }
end

local function probe_extracted_binding(captured_scars, expected_mode)
    local expect_pimprez = expected_mode == 'pimprez'
    local probes = {
        {
            region = 40,
            depth = 2,
            frame = 'standard',
            instance = 'V2_PERONNE_D1_HARDECOURT_1916',
            want = not expect_pimprez,
        },
        {
            region = 38,
            depth = 1,
            frame = 'wide',
            instance = 'V2_NOYON_D0_PIMPREZ_1916',
            want = expect_pimprez,
        },
    }
    for i = 1, #probes do
        local p = probes[i]
        local h = build_tactical_harness({
            omit_attach = true,
            region = p.region,
            depth = p.depth,
            instance = p.instance,
        })
        local r_env = h.rules_with_heavy(h.env.V2Engine)
        local field = {
            ordinary = true,
            region = p.region,
            depth = p.depth,
            instance = p.instance,
            frame = p.frame,
            defender = 'Faction2_Strategic',
        }
        local function not_load()
            return false
        end
        local ctrl = captured_scars(make_direct_attach_spec(h, r_env, field, not_load))
        ctrl.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
        check(ctrl.stats().opened == p.want, 'extracted arg 6 target match for ' .. p.instance)
    end
end

local function test_install_contract(expected_mode)
    local s = build_tactical_harness({ omit_attach = true })
    local r_env = s.rules_with_heavy(s.env.V2Engine)
    check(type(r_env.scars) == 'table' and r_env.scars.id == 'scars', 'install attaches env.scars')
    check(type(r_env.scarsData) == 'table' and r_env.scarsData.version == 1, 'install attaches scarsData')
    check(type(r_env.scars_rt) == 'table' and r_env.scars_rt.module == 'V2_Scars', 'install attaches scars_rt')
    check(type(s.heavy.attach) == 'function', 'exports default Hardecourt attach')
    check(type(s.heavy.attach_pimprez) == 'function', 'exports separate Pimprez attach_pimprez')
    local ret = s.heavy.install(r_env)
    check(ret == r_env, 'install mutates env in-place and returns env')
    check(not pcall(s.heavy.install, nil), 'install rejects nil env')
    check(not pcall(s.heavy.install, {}), 'install rejects env without log')
    if extracted_root then
        local captured_scars, install_err = nil, nil
        local env = make_base_sandbox()
        env.PG = { IsLoad = false }
        env.Get_Is_Campaign = function()
            return true
        end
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
        probe_extracted_binding(captured_scars, expected_mode)
    end
end

local function heavy_spell(pt)
    return { id = pt.id, kind = HEAVY_TYPE, x = pt.x, y = pt.y }
end

local function run_sample_ticks(s, hits)
    local pts = hits
        or {
            { id = 5001, x = -1200, y = 1400 },
            { id = 5002, x = -1050, y = 1520 },
            { id = 5003, x = -900, y = 1650 },
        }
    -- Tick 1: 2 Heavy Precision shells + 3 real non-Heavy ground allowlist types (filtered)
    -- + prebattle/reticle/recon ignores + airburst + positionless ENVIRONMENTSPELLOBJECT.
    local env_spell = { id = 9001, kind = 'ENVIRONMENTSPELLOBJECT', no_pos = true }
    s.spells = {
        env_spell,
        { id = 9002, kind = RETICLE_TYPE, no_pos = true },
        { id = 9003, kind = RECON_TYPE, no_pos = true },
        { id = 9004, kind = PRE_TYPE, no_pos = true },
        { id = 9005, kind = SUPPRESS_TYPE, no_pos = true },
        { id = 9006, kind = ROLLING_TYPE, no_pos = true },
        { id = 9007, kind = MORTAR_TYPE, no_pos = true },
        { id = 9008, kind = AIR_TYPE, x = 200, y = 200 },
        heavy_spell(pts[1]),
        heavy_spell(pts[2]),
    }
    s.fire_tick()

    -- Tick 2: 1-tick dip where shell 2 disappears transiently while shell 1 stays live.
    s.spells = { env_spell, heavy_spell(pts[1]) }
    s.fire_tick()

    -- Tick 3: shell 2 reappears at same position alongside new shell 3.
    s.spells = { env_spell, heavy_spell(pts[1]), heavy_spell(pts[2]), heavy_spell(pts[3]) }
    s.fire_tick()
end

local function count_table_entries(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

local function verify_strategic_roundtrip(s, kv, orig_set, prior_ticket, next_ticket, expected)
    local exp = expected or { region = 40, depth = 2, frame = 'standard', cells = 1 }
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
        { region = exp.region, depth = exp.depth },
        'return'
    )
    check(kv.data['df.sc.end'] == nil, 'standing_resume deletes df.sc.end')
    check(type(scars_book) == 'table', 'standing_resume stores scars book cleanly from nil saved.scars')
    local decoded = strat_env.scars.open_book(scars_book, strat_env.scarsData)
    local stored = strat_env.scars.resolve_field(decoded, exp.region, exp.depth)
    check(
        stored ~= nil and stored.frame == exp.frame and count_table_entries(stored.cells) == exp.cells,
        'stored field matches frame and exact cell count'
    )

    -- Separate next-arm capacity proof: df.sc.b1 published cleanly while preserving >= 8 spare KV slots.
    local buckets = strat_env.scars_rt.standing_publish(strat_env, strat_link, next_ticket, scars_book)
    check(buckets == 1 and type(kv.data['df.sc.b1']) == 'string', 'next arm publishes df.sc.b1')
    check((32 - kv.count()) >= 8, 'preserves >= 8 spare KV slots')
    return scars_book
end

local function watch_hg_before_scars_end(s, kv, hg_key)
    local orig_set = kv.set
    kv.set = function(k, v)
        if k == 'df.sc.end' then
            check(s.cache_order[1] == 'survey_hg' and kv.data[hg_key] == 'HG_OK', 'HG before df.sc.end')
            s.cache_order[#s.cache_order + 1] = 'scars_end'
        end
        return orig_set(k, v)
    end
    return orig_set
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
    local orig_set = watch_hg_before_scars_end(s, kv, 'df.hg.40.2')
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
    check(count_logs(s.logs, 'HEAVY_RETURN prebegin') == 0, 'Hardecourt emits no prebegin')
    check(count_logs(s.logs, 'HEAVY_RETURN retained') == 0, 'Hardecourt emits no retained')
    check(count_logs(s.logs, 'HEAVY_RETURN plan') == 0, 'Hardecourt emits no plan')
    check(count_logs(s.logs, 'HEAVY_RETURN close_cells') == 0, 'Hardecourt emits no close_cells')
    check(not has_log(s.logs, 'impact_omitted='), 'Hardecourt close format unchanged')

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
    local direct_field = {
        ordinary = true,
        region = 40,
        depth = 2,
        instance = 'V2_PERONNE_D1_HARDECOURT_1916',
        frame = 'standard',
    }
    for _, bad_load in ipairs({
        false,
        function()
            return nil
        end,
    }) do
        local ctrl = s.heavy.attach(make_direct_attach_spec(s, r_env, direct_field, bad_load or nil))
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

local function make_visual_hook_spy(enabled)
    local seen = {
        begin = 0,
        patches = 0,
        craters = 0,
        woods = 0,
        close = 0,
        extra = 0,
        unrelated = 0,
        region = 0,
        depth = 0,
        frame = '',
    }
    local hooks = {
        enabled = enabled,
        Scars_Begin = function(_, _, region, depth, meta)
            seen.begin = seen.begin + 1
            seen.region, seen.depth = region, depth
            seen.frame = type(meta) == 'table' and tostring(meta.frame) or ''
            return true
        end,
        Scars_Apply_Patch = function()
            seen.patches = seen.patches + 1
            return true
        end,
        Scars_Apply_Crater = function()
            seen.craters = seen.craters + 1
            return true
        end,
        Scars_Apply_Wood = function()
            seen.woods = seen.woods + 1
            return true
        end,
        Scars_End = function()
            seen.close = seen.close + 1
            return true
        end,
        Scars_Extra = function()
            seen.extra = seen.extra + 1
            return true
        end,
    }
    return hooks, seen
end

local function assert_no_visual_hooks(seen, label)
    check(
        seen.begin == 0
            and seen.patches == 0
            and seen.craters == 0
            and seen.woods == 0
            and seen.close == 0
            and seen.extra == 0,
        label
    )
end

local function attach_raw_link_spies(link)
    local raw_hooks, raw_seen = make_visual_hook_spy(true)
    for k, v in pairs(raw_hooks) do
        if k ~= 'enabled' then
            link[k] = v
        end
    end
    link.Custom_Ping = function(tag)
        raw_seen.unrelated = raw_seen.unrelated + 1
        return 'pong:' .. tostring(tag)
    end
    return raw_seen
end

local function run_raw_link_probe(profile, seed_b1, ticket, visual_hooks)
    local kv = make_kv_store(32)
    if seed_b1 ~= nil then
        kv.data['df.sc.b1'] = seed_b1
    end
    local s = build_tactical_harness({
        omit_attach = true,
        profile = profile,
        kv = kv,
        ticket = ticket,
    })
    local raw_link = s.env.V2Engine
    local raw_seen = attach_raw_link_spies(raw_link)
    local r_env = s.rules_with_heavy(raw_link)
    local real_open = r_env.scars_rt.open
    local wrapped_rt = {}
    for k, v in pairs(r_env.scars_rt) do
        wrapped_rt[k] = v
    end
    local seen_link = nil
    function wrapped_rt.open(env, host)
        seen_link = host.link
        check(
            type(host.link.Custom_Ping) == 'function' and host.link.Custom_Ping('ok') == 'pong:ok',
            'unrelated link call preserved'
        )
        check(host.link.Scars_Apply_Wood == nil, 'Scars_Apply_Wood masked on wrapped link')
        check(host.link.Scars_Extra == nil, 'Scars_Extra masked on wrapped link')
        return real_open(env, host)
    end
    r_env.scars_rt = wrapped_rt
    local cfg = resolve_cfg({ profile = profile })
    local field = {
        ordinary = true,
        region = cfg.region,
        depth = cfg.depth,
        instance = cfg.instance,
        frame = profile == 'pimprez' and 'wide' or 'standard',
        defender = 'Faction2_Strategic',
    }
    local function not_load()
        return false
    end
    local spec = make_direct_attach_spec(s, r_env, field, not_load)
    spec.visual_hooks = visual_hooks
    local ctrl = attach_heavy_profile(s.heavy, profile, spec)
    ctrl.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
    ctrl.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    ctrl.on_close()
    check(raw_seen.unrelated == 1, 'unrelated raw link method called once')
    assert_no_visual_hooks(raw_seen, profile .. ': raw link Scars_* never called')
    return s, seen_link
end

local function test_raw_link_scars_masking_and_incomplete_hooks(seed_b1)
    -- Hardecourt default (nil) and enabled=true: raw Scars_* and spec hooks BOTH masked.
    local _, hc_nil_link = run_raw_link_probe('hardecourt', nil, 'DF_2_60', nil)
    check(hc_nil_link ~= nil and hc_nil_link.Scars_Begin == nil, 'Hardecourt nil masks raw Scars_*')
    local hc_hooks, hc_seen = make_visual_hook_spy(true)
    local _, hc_on_link = run_raw_link_probe('hardecourt', nil, 'DF_2_61', hc_hooks)
    check(hc_on_link ~= nil and hc_on_link.Scars_Begin == nil, 'Hardecourt enabled masks all Scars_*')
    assert_no_visual_hooks(hc_seen, 'Hardecourt never invokes spec hooks')

    -- Pimprez default (nil) and enabled=false: raw Scars_* masked, record-only.
    local s_nil, pm_nil_link = run_raw_link_probe('pimprez', seed_b1, 'DF_2_42', nil)
    check(pm_nil_link ~= nil and pm_nil_link.Scars_Begin == nil, 'Pimprez default masks raw Scars_*')
    check(
        has_log(s_nil.logs, 'Scars hooks absent or declined; running fail-open record-only'),
        'Pimprez default runs record-only despite raw Scars_*'
    )
    local off_hooks, off_seen = make_visual_hook_spy(false)
    local _, pm_off_link = run_raw_link_probe('pimprez', seed_b1, 'DF_2_42', off_hooks)
    check(pm_off_link ~= nil and pm_off_link.Scars_Begin == nil, 'Pimprez disabled masks raw Scars_*')
    assert_no_visual_hooks(off_seen, 'Pimprez disabled never invokes spec hooks')

    -- Pimprez enabled=true with incomplete 4-hook set: masks raw Scars_* AND refuses partial spec.
    local incomplete_cases = {
        { drop = 'Scars_Begin', val = nil },
        { drop = 'Scars_Apply_Patch', val = nil },
        { drop = 'Scars_Apply_Crater', val = nil },
        { drop = 'Scars_End', val = nil },
        { drop = 'Scars_End', val = 'not_a_function' },
    }
    for i = 1, #incomplete_cases do
        local inc = incomplete_cases[i]
        local bad_hooks, bad_seen = make_visual_hook_spy(true)
        bad_hooks[inc.drop] = inc.val
        local s_inc, inc_link = run_raw_link_probe('pimprez', seed_b1, 'DF_2_42', bad_hooks)
        check(inc_link ~= nil and inc_link.Scars_Begin == nil, 'incomplete spec masks ' .. inc.drop)
        assert_no_visual_hooks(bad_seen, 'incomplete spec never invokes hooks: ' .. inc.drop)
        check(
            has_log(s_inc.logs, 'Scars hooks absent or declined; running fail-open record-only'),
            'incomplete spec fails open record-only: ' .. inc.drop
        )
    end

    -- Pimprez enabled=true with complete 4-hook set: forwards ONLY spec's 4 ground hooks.
    local ok_hooks, ok_seen = make_visual_hook_spy(true)
    local _, ok_link = run_raw_link_probe('pimprez', seed_b1, 'DF_2_42', ok_hooks)
    check(ok_link ~= nil and ok_link.Scars_Begin == ok_hooks.Scars_Begin, 'forwards spec Scars_Begin')
    check(ok_seen.begin == 1 and ok_seen.patches == 1 and ok_seen.craters == 1, 'spec ground hooks run')
    check(ok_seen.woods == 0 and ok_seen.extra == 0 and ok_seen.close == 1, 'wood/extra masked, End once')
end

local function open_visual_hook_probe(profile, enabled, seed_b1, ticket)
    local hooks, seen = make_visual_hook_spy(enabled)
    local kv = make_kv_store(32)
    if seed_b1 ~= nil then
        kv.data['df.sc.b1'] = seed_b1
    end
    local s = build_tactical_harness({
        profile = profile,
        kv = kv,
        ticket = ticket,
        visual_hooks = hooks,
    })
    s.phase('PRE_BATTLE')
    return s, seen
end

local function finish_battle_without_ticks(s, label)
    s.env.SetObjectiveText('obj')
    s.drain_survey()
    s.phase('BATTLE')
    s.phase('POST_BATTLE')
    check(s.cache_cb() == 'survey_ret', label)
end

local function test_pimprez_visual_hooks_gated_pre_begin(seed_b1)
    -- Negative 1: Pimprez stays dormant when visual_hooks.enabled is false.
    local _, off_seen = open_visual_hook_probe('pimprez', false, seed_b1, 'DF_2_42')
    assert_no_visual_hooks(off_seen, 'dormant when enabled=false')

    -- Negative 2: Hardecourt default NEVER forwards visual_hooks even when enabled=true.
    local _, hc_seen = open_visual_hook_probe('hardecourt', true, nil, 'DF_2_44')
    assert_no_visual_hooks(hc_seen, 'Hardecourt never forwards hooks')

    -- Positive: gated Pimprez TEST forwards ground-only Scars_* hooks during PRE_BATTLE before Begin.
    local s_on, on_seen = open_visual_hook_probe('pimprez', true, seed_b1, 'DF_2_42')
    check(
        on_seen.begin == 1 and on_seen.region == 38 and on_seen.depth == 1 and on_seen.frame == 'wide',
        'gated Pimprez fires Scars_Begin pre-Begin with 38:1 wide'
    )
    check(
        on_seen.patches == 1 and on_seen.craters == 1,
        'gated Pimprez dispatches dry A ground placements pre-Begin (wet 13,5 suppressed)'
    )
    check(on_seen.woods == 0, 'ground-only Pimprez gate never forwards Scars_Apply_Wood')
    check(on_seen.close == 0, 'Scars_End waits until close')
    check(
        has_log(
            s_on.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=matched close=replace'
                .. ' retained=2 wood_cells=0 plan=1/1/0 batch=committed active=1 committed=1'
                .. ' sent=1/1/0 ticket=DF_2_42'
        ),
        'gated Pimprez logs batch=committed prebegin receipt'
    )
    finish_battle_without_ticks(s_on, 'gated Pimprez preserves Survey/HG cache return')
    check(on_seen.close == 1, 'gated Pimprez fires Scars_End once on close')
end

local function encode_synthetic_38_1_bucket(ticket, cell_specs)
    local h = build_tactical_harness({ omit_attach = true, profile = 'pimprez', ticket = ticket })
    local r_env = h.rules_with_heavy(h.env.V2Engine)
    local grid = assert(
        r_env.scars.new_grid(38, 1, 'wide', r_env.scarsData, { era = 1916, battles = 1 }),
        'synthetic 38:1 grid'
    )
    for i = 1, #cell_specs do
        local sp = cell_specs[i]
        grid.cells[tostring(sp.c) .. ',' .. tostring(sp.r)] = {
            shell = sp.shell,
            wood = sp.wood or 0,
            dead = 0,
            fresh = 3,
            bias = 0,
            quiet = 0,
            scrub = 0,
        }
    end
    local pkt = assert(r_env.scars.encode_grid(grid, r_env.scarsData), 'synthetic 38:1 packet')
    return ticket .. '\n' .. pkt
end

local function test_pimprez_transport_and_batch_states(seed_b1)
    -- 1) Fallback allowlisted reason (wrong-ticket bucket -> ticket_mismatch, never conflated with fresh).
    local kv_fb = make_kv_store(32)
    kv_fb.data['df.sc.b1'] = seed_b1
    local s_fb = build_tactical_harness({ profile = 'pimprez', kv = kv_fb, ticket = 'DF_2_43' })
    s_fb.phase('PRE_BATTLE')
    check(has_log(s_fb.logs, 'Scars fallback 38:1 ticket_mismatch'), 'preserves original fallback log')
    check(
        has_log(
            s_fb.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=fallback reason=ticket_mismatch'
                .. ' close=delta retained=0 wood_cells=0 plan=0/0/0 batch=declined active=0'
                .. ' committed=0 sent=0/0/0 ticket=DF_2_43'
        ),
        'fallback logs allowlisted reason and transport=fallback'
    )

    -- 2) Arbitrary non-allowlisted fallback text maps strictly to reason=other while keeping raw log.
    local h_raw = build_tactical_harness({ omit_attach = true, profile = 'pimprez', ticket = 'DF_2_46' })
    local r_raw = h_raw.rules_with_heavy(h_raw.env.V2Engine)
    local real_open = r_raw.scars_rt.open
    local fake_rt = {}
    for k, v in pairs(r_raw.scars_rt) do
        fake_rt[k] = v
    end
    function fake_rt.open(env, host)
        local opened, err = real_open(env, host)
        env.log('Scars fallback 38:1 raw_untrusted_text_xyz')
        return opened, err
    end
    r_raw.scars_rt = fake_rt
    local f_raw = {
        ordinary = true,
        region = 38,
        depth = 1,
        instance = 'V2_NOYON_D0_PIMPREZ_1916',
        frame = 'wide',
        defender = 'Faction2_Strategic',
    }
    local function not_load()
        return false
    end
    local ctrl_raw = h_raw.heavy.attach_pimprez(make_direct_attach_spec(h_raw, r_raw, f_raw, not_load))
    ctrl_raw.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
    check(has_log(h_raw.logs, 'Scars fallback 38:1 raw_untrusted_text_xyz'), 'preserves raw fallback output')
    check(
        has_log(h_raw.logs, 'HEAVY_RETURN prebegin region=38 depth=1 transport=fallback reason=other '),
        'non-allowlisted fallback reason mapped to other'
    )
    check(not has_log(h_raw.logs, 'reason=raw_untrusted_text_xyz'), 'raw reason text never echoed')

    -- 3) Distinct batch_status: empty_cleared (enabled on empty) and voided (patch refusal).
    local s_emp = open_visual_hook_probe('pimprez', true, nil, 'DF_2_45')
    check(
        has_log(
            s_emp.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=fresh close=delta retained=0'
                .. ' wood_cells=0 plan=0/0/0 batch=empty_cleared active=1 committed=1'
                .. ' sent=0/0/0 ticket=DF_2_45'
        ),
        'enabled empty opening logs batch=empty_cleared'
    )
    local void_hooks = make_visual_hook_spy(true)
    void_hooks.Scars_Apply_Patch = function()
        return false
    end
    local kv_v = make_kv_store(32)
    kv_v.data['df.sc.b1'] = seed_b1
    local s_v = build_tactical_harness({
        profile = 'pimprez',
        kv = kv_v,
        ticket = 'DF_2_42',
        visual_hooks = void_hooks,
    })
    s_v.phase('PRE_BATTLE')
    check(has_log(s_v.logs, 'Scars opening batch voided: patch_1'), 'preserves voided log')
    check(
        has_log(
            s_v.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=matched close=replace retained=2'
                .. ' wood_cells=0 plan=1/1/0 batch=voided active=0 committed=0'
                .. ' sent=0/0/0 ticket=DF_2_42'
        ),
        'voided opening logs batch=voided with active=0 committed=0'
    )

    -- 4) Dated :clock bucket matches pre-Begin (retained=2, plan=1/1/0) with close=delta
    -- and reports battle-only delta cells in close_cells (excluding prior retained cells).
    local kv_clk = make_kv_store(32)
    local nl = assert(seed_b1:find('\n', 1, true), 'seed_b1 header newline')
    kv_clk.data['df.sc.b1'] = 'DF_2_47:clock' .. seed_b1:sub(nl)
    local s_clk = build_tactical_harness({ profile = 'pimprez', kv = kv_clk, ticket = 'DF_2_47' })
    s_clk.phase('PRE_BATTLE')
    s_clk.env.SetObjectiveText('obj')
    s_clk.drain_survey()
    check(has_log(s_clk.logs, 'Scars match 38:1 cells=2 battles=1'), 'dated :clock matches prior 38:1 grid')
    check(
        has_log(
            s_clk.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=matched close=delta retained=2'
                .. ' wood_cells=0 plan=1/1/0 batch=declined active=0 committed=0'
                .. ' sent=0/0/0 ticket=DF_2_47'
        ),
        'dated :clock prebegin logs transport=matched close=delta with prior retained=2'
    )
    check(
        has_log(s_clk.logs, 'HEAVY_RETURN retained total=2 shown=2 omitted=0 ticket=DF_2_47 cells=4,6:2 13,5:1'),
        'dated :clock retained logs prior cells pre-Begin'
    )
    s_clk.phase('BATTLE')
    s_clk.spells = { { id = 5410, kind = HEAVY_TYPE, x = -13659.9, y = -15519.9 } }
    s_clk.fire_tick()
    s_clk.phase('POST_BATTLE')
    check(s_clk.cache_cb() == 'survey_ret', 'dated :clock wrap_cache forwards return')
    check(
        has_log(s_clk.logs, 'Scars close 38:1 cells=1 impacts=1 mode=delta written=true'),
        'dated :clock closes in delta mode with battle-only cell count'
    )
    check(
        has_log(s_clk.logs, 'HEAVY_RETURN close region=38 depth=1 scans=1 recorded=1 ')
            and has_log(
                s_clk.logs,
                'impacts=1 cells=1 end_written=1 ticket=DF_2_47 impact_logged=1 impact_omitted=0'
            ),
        'dated :clock close logs battle-only impacts=1 cells=1'
    )
    check(
        has_log(s_clk.logs, 'HEAVY_RETURN close_cells total=1 shown=1 omitted=0 ticket=DF_2_47 cells=0,0:1'),
        'dated :clock close_cells logs battle-only delta cell (0,0) without prior retained cells'
    )
end

local function test_pimprez_dry_a_vs_wet_and_caps()
    -- Real scarsData.wet_cells['38:1']: dry Flag A (4,6) drawn vs wet R03 (2,3)/(3,3) & Oise (4,12)
    -- recorded in retained but suppressed in plan, plus 0 woods.
    local kv_w = make_kv_store(32)
    kv_w.data['df.sc.b1'] = encode_synthetic_38_1_bucket('DF_2_70', {
        { c = 4, r = 6, shell = 2 },
        { c = 2, r = 3, shell = 2 },
        { c = 3, r = 3, shell = 2 },
        { c = 4, r = 12, shell = 2 },
    })
    local s_w = build_tactical_harness({
        profile = 'pimprez',
        kv = kv_w,
        ticket = 'DF_2_70',
    })
    s_w.phase('PRE_BATTLE')
    check(
        has_log(
            s_w.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=matched close=replace retained=4'
                .. ' wood_cells=0 plan=1/1/0 batch=declined active=0 committed=0'
                .. ' sent=0/0/0 ticket=DF_2_70'
        ),
        'dry-A vs wet prebegin shows 4 retained, 0 wood_cells, 1/1/0 plan'
    )
    check(
        has_log(
            s_w.logs,
            'HEAVY_RETURN retained total=4 shown=4 omitted=0 ticket=DF_2_70'
                .. ' cells=2,3:2 3,3:2 4,6:2 4,12:2'
        ),
        'retained lists all 4 cells in deterministic order'
    )
    check(
        has_log(s_w.logs, 'HEAVY_RETURN plan kind=patch total=1 shown=1 omitted=0 ticket=DF_2_70 items=4,6@'),
        'only dry A (4,6) planned as patch'
    )
    check(
        has_log(s_w.logs, 'HEAVY_RETURN plan kind=crater total=1 shown=1 omitted=0 ticket=DF_2_70 items=4,6@'),
        'only dry A (4,6) planned as crater'
    )
    check(
        not has_log(s_w.logs, '2,3@') and not has_log(s_w.logs, '3,3@') and not has_log(s_w.logs, '4,12@'),
        'real wet_cells mask suppresses R03 and northern Oise in plan'
    )
    check(count_logs(s_w.logs, 'HEAVY_RETURN plan kind=wood') == 0, 'no wood plan emitted')

    -- Cap overflow (16 dry spaced cells -> 16 patches & 16 craters, shown=12 omitted=4) + <= 512B ABI.
    local many = {}
    for r = 10, 16, 2 do
        for c = 9, 15, 2 do
            many[#many + 1] = { c = c, r = r, shell = 2 + (r % 3) }
        end
    end
    local long_ticket = 'DF_4294967295_10000'
    local kv_m = make_kv_store(32)
    kv_m.data['df.sc.b1'] = encode_synthetic_38_1_bucket(long_ticket, many)
    local s_m = build_tactical_harness({ profile = 'pimprez', kv = kv_m, ticket = long_ticket })
    s_m.phase('PRE_BATTLE')
    check(
        has_log(
            s_m.logs,
            'HEAVY_RETURN retained total=16 shown=12 omitted=4 ticket=' .. long_ticket .. ' cells='
        ),
        'retained caps at 12 with explicit omitted=4'
    )
    check(
        has_log(
            s_m.logs,
            'HEAVY_RETURN plan kind=patch total=16 shown=12 omitted=4 ticket=' .. long_ticket .. ' items='
        ),
        'patch plan caps at 12 with explicit omitted=4'
    )
    check(
        has_log(
            s_m.logs,
            'HEAVY_RETURN plan kind=crater total=16 shown=12 omitted=4 ticket=' .. long_ticket .. ' items='
        ),
        'crater plan caps at 12 with explicit omitted=4'
    )
end

local function test_pimprez_boundary_cells_and_impact_cap()
    local kv = make_kv_store(32)
    local s = build_tactical_harness({ profile = 'pimprez', kv = kv, ticket = 'DF_2_71' })
    s.phase('PRE_BATTLE')
    s.env.SetObjectiveText('obj')
    s.drain_survey()
    s.phase('BATTLE')
    -- Shell 1 sits at -7260.001 (rounds to -7260.00 border col 3|4 -> pre-rounding cell=3,6).
    -- Shell 2 sits outside wide x_origin=-13660 -> cell=out (distinct from 0,0).
    -- Shell 3 sits inside cell 0,0; shells 4..66 exceed the 64-line impact log cap by 2.
    local spells = {
        { id = 5301, kind = HEAVY_TYPE, x = -7260.001, y = -4410 },
        { id = 5302, kind = HEAVY_TYPE, x = -14000, y = -4410 },
        { id = 5303, kind = HEAVY_TYPE, x = -13659.9, y = -15519.9 },
    }
    for i = 4, 66 do
        spells[i] = { id = 5300 + i, kind = HEAVY_TYPE, x = -6260, y = -4410 }
    end
    s.spells = spells
    s.fire_tick()
    s.phase('POST_BATTLE')
    check(s.cache_cb() == 'survey_ret', 'boundary/cap battle preserves Survey/HG return')
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=1 tick=1 x=-7260.00 y=-4410.00 w=4 cell=3,6 ticket=DF_2_71'),
        'pre-rounding boundary resolves cell=3,6 not 4,6'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=2 tick=1 x=-14000.00 y=-4410.00 w=4 cell=out ticket=DF_2_71'),
        'out-of-grid impact logs cell=out distinct from 0,0'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=3 tick=1 x=-13659.90 y=-15519.90 w=4 cell=0,0 ticket=DF_2_71'),
        'real (0,0) impact logs cell=0,0'
    )
    check(count_logs(s.logs, 'HEAVY_RETURN impact ') == 64, 'impact log cap stops at 64 lines')
    check(
        has_log(s.logs, 'impacts=66 cells=3 end_written=1 ticket=DF_2_71 impact_logged=64 impact_omitted=2'),
        'close reports exact impact_logged and impact_omitted beyond cap'
    )
    check(
        has_log(
            s.logs,
            'HEAVY_RETURN close_cells total=3 shown=3 omitted=0 ticket=DF_2_71 cells=4,6:3 0,0:1 3,6:1'
        ),
        'close_cells logs exact sorted closing cells with ticket'
    )
end

local function test_pimprez_observer_failure_isolation()
    -- Adverse control: snapshot/plan/stats/world_to_cell throw, yet open/on_impact/on_close
    -- still succeed, return original values, write df.sc.end, and emit unavailable diagnostics.
    local kv = make_kv_store(32)
    local h = build_tactical_harness({ omit_attach = true, profile = 'pimprez', kv = kv, ticket = 'DF_2_72' })
    local r_env = h.rules_with_heavy(h.env.V2Engine)
    local real_open = r_env.scars_rt.open
    local broken_rt = {}
    for k, v in pairs(r_env.scars_rt) do
        broken_rt[k] = v
    end
    local impact_ok, close_ok = nil, nil
    local stats_fault = true
    function broken_rt.open(env, host)
        local drv, err = real_open(env, host)
        if not drv then
            return nil, err
        end
        local base_stats = drv.stats
        drv.snapshot = function()
            error('snapshot fault')
        end
        drv.plan = function()
            error('plan fault')
        end
        drv.stats = function()
            if stats_fault then
                error('stats fault')
            end
            return base_stats()
        end
        local base_impact = drv.on_impact
        drv.on_impact = function(x, y, w, in_wood)
            impact_ok = base_impact(x, y, w, in_wood)
            return impact_ok
        end
        local base_close = drv.on_close
        drv.on_close = function()
            close_ok = base_close()
            return close_ok
        end
        return drv
    end
    r_env.scars_rt = broken_rt
    local broken_scars = {}
    for k, v in pairs(r_env.scars) do
        broken_scars[k] = v
    end
    broken_scars.world_to_cell = function()
        error('world_to_cell fault')
    end
    r_env.scars = broken_scars
    local field = {
        ordinary = true,
        region = 38,
        depth = 1,
        instance = 'V2_NOYON_D0_PIMPREZ_1916',
        frame = 'wide',
        defender = 'Faction2_Strategic',
    }
    local function not_load()
        return false
    end
    local ctrl = h.heavy.attach_pimprez(make_direct_attach_spec(h, r_env, field, not_load))
    ctrl.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
    ctrl.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    -- Let V2_Scars.can_scan_driver read drv.stats during tick; re-arm fault before close.
    stats_fault = false
    h.spells = { { id = 5401, kind = HEAVY_TYPE, x = -6260, y = -4410 } }
    h.fire_tick()
    stats_fault = true
    ctrl.on_close()
    check(impact_ok == true and close_ok == true, 'on_impact and on_close preserve original true returns')
    check(type(kv.data['df.sc.end']) == 'string', 'df.sc.end still written despite observer faults')
    check(
        has_log(
            h.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=fresh close=na'
                .. ' retained=na wood_cells=na plan=na batch=na active=na committed=na'
                .. ' sent=na ticket=DF_2_72'
        ),
        'failed prebegin marks fields na rather than zero'
    )
    check(
        has_log(h.logs, 'HEAVY_RETURN retained status=unavailable ticket=DF_2_72'),
        'failed snapshot logs retained status=unavailable not cells=none'
    )
    check(
        has_log(h.logs, 'HEAVY_RETURN plan status=unavailable ticket=DF_2_72'),
        'failed plan logs plan status=unavailable not items=none'
    )
    check(
        has_log(h.logs, 'HEAVY_RETURN impact n=1 tick=1 x=-6260.00 y=-4410.00 w=4 cell=unknown ticket=DF_2_72'),
        'failed cell lookup logs cell=unknown distinct from cell=out'
    )
    check(
        has_log(
            h.logs,
            'HEAVY_RETURN close region=38 depth=1 scans=na recorded=na failed=na'
                .. ' truncated=na airburst=na filtered_ground=0 env_seen=0 ignored_seen=0'
                .. ' dips_seen=0 dips_collapsed=0 impacts=na cells=na end_written=1'
                .. ' ticket=DF_2_72 impact_logged=1 impact_omitted=na'
        ),
        'adverse close marks all failed sources na with no false zeros'
    )
    check(not has_log(h.logs, 'scans=0'), 'adverse close never logs scans=0')
    check(not has_log(h.logs, 'impacts=0'), 'adverse close never logs impacts=0')
    check(not has_log(h.logs, 'cells=0'), 'adverse close never logs cells=0')
    check(
        has_log(h.logs, 'HEAVY_RETURN close_cells status=unavailable ticket=DF_2_72'),
        'failed close snapshot logs close_cells status=unavailable not cells=none'
    )

    -- Independent ctrl.stats fault: scans=na while opened.stats/snapshot stay exact (impacts=1 cells=1).
    local kv2 = make_kv_store(32)
    local h2 = build_tactical_harness({ omit_attach = true, profile = 'pimprez', kv = kv2, ticket = 'DF_2_73' })
    local base_req = h2.env.require
    h2.env.require = function(name)
        local mod = base_req(name)
        if name == 'V2.V2_Scars' then
            local wrapped = {}
            for k, v in pairs(mod) do
                wrapped[k] = v
            end
            wrapped.attach = function(spec)
                local inner = mod.attach(spec)
                inner.stats = function()
                    error('ctrl stats fault')
                end
                return inner
            end
            return wrapped
        end
        return mod
    end
    local r2 = h2.rules_with_heavy(h2.env.V2Engine)
    local ctrl2 = h2.heavy.attach_pimprez(make_direct_attach_spec(h2, r2, field, not_load))
    ctrl2.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE', false)
    ctrl2.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    h2.spells = { { id = 5402, kind = HEAVY_TYPE, x = -6260, y = -4410 } }
    h2.fire_tick()
    ctrl2.on_close()
    check(
        has_log(h2.logs, 'HEAVY_RETURN close region=38 depth=1 scans=na recorded=na failed=na ')
            and has_log(
                h2.logs,
                'impacts=1 cells=1 end_written=1 ticket=DF_2_73 impact_logged=1 impact_omitted=0'
            ),
        'independent ctrl.stats fault marks scans=na while preserving real impacts=1 cells=1'
    )
    check(not has_log(h2.logs, 'scans=0'), 'independent ctrl.stats fault never logs scans=0')
    check(
        has_log(h2.logs, 'HEAVY_RETURN close_cells total=1 shown=1 omitted=0 ticket=DF_2_73 cells=4,6:1'),
        'independent ctrl.stats fault preserves exact close_cells'
    )
end

local function test_pimprez_38_1_record_return_and_cross_approach_match()
    -- Battle 1: fresh 37->38:1 Pimprez (mutating routes[38].source=37 proves not hardwired to ref 24).
    local kv = make_kv_store(32)
    local s = build_tactical_harness({
        profile = 'pimprez',
        kv = kv,
        ticket = 'DF_2_41',
        mutate_depth = function(d)
            d.routes[38].source = 37
        end,
    })
    s.phase('PRE_BATTLE')
    s.env.SetObjectiveText('obj')
    s.drain_survey()
    check(
        has_log(
            s.logs,
            'HEAVY_RETURN open region=38 depth=1 instance=V2_NOYON_D0_PIMPREZ_1916'
                .. ' frame=wide route_frame=wide early=nil ticket=DF_2_41'
        ),
        'Pimprez 38:1 open receipt with wide frame'
    )
    check(has_log(s.logs, 'Scars hooks absent or declined; running fail-open record-only'), 'visuals dormant')
    check(
        has_log(
            s.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=fresh close=delta retained=0'
                .. ' wood_cells=0 plan=0/0/0 batch=declined active=0 committed=0'
                .. ' sent=0/0/0 ticket=DF_2_41'
        ),
        'Battle 1 Pimprez prebegin summary'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN retained total=0 shown=0 omitted=0 ticket=DF_2_41 cells=none'),
        'Battle 1 Pimprez empty retained list'
    )

    s.phase('BATTLE')
    run_sample_ticks(s, {
        { id = 5201, x = -6260, y = -4410 },
        { id = 5202, x = -6100, y = -4380 },
        { id = 5203, x = 7730, y = -6010 },
    })
    s.phase('POST_BATTLE')

    local orig_set = watch_hg_before_scars_end(s, kv, 'df.hg.38.1')
    check(s.cache_cb() == 'survey_ret', 'Pimprez wrap_cache preserves Survey/HG return')
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=1 tick=1 x=-6260.00 y=-4410.00 w=4 cell=4,6 ticket=DF_2_41'),
        'Pimprez hit 1 with cell and ticket'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=2 tick=1 x=-6100.00 y=-4380.00 w=4 cell=4,6 ticket=DF_2_41'),
        'Pimprez hit 2 with cell and ticket'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN impact n=3 tick=3 x=7730.00 y=-6010.00 w=4 cell=13,5 ticket=DF_2_41'),
        'Pimprez hit 3 distinct cell with ticket'
    )
    check(
        has_log(
            s.logs,
            'HEAVY_RETURN close region=38 depth=1 scans=3 recorded=3 failed=0 truncated=0'
                .. ' airburst=1 filtered_ground=3 env_seen=3 ignored_seen=3 dips_seen=1 dips_collapsed=1'
                .. ' impacts=3 cells=2 end_written=1 ticket=DF_2_41 impact_logged=3 impact_omitted=0'
        ),
        'Pimprez close exact counts across 2 distinct wide cells'
    )
    check(
        has_log(s.logs, 'HEAVY_RETURN close_cells total=2 shown=2 omitted=0 ticket=DF_2_41 cells=4,6:2 13,5:1'),
        'Battle 1 close_cells logs exact sorted cells'
    )
    check(has_log(s.logs, 'Scars close 38:1 cells=2 impacts=3 mode=delta written=true'), 'Pimprez Scars close')
    local scars_book = verify_strategic_roundtrip(s, kv, orig_set, 'DF_2_41', 'DF_2_42', {
        region = 38,
        depth = 1,
        frame = 'wide',
        cells = 2,
    })
    local strat_env = s.rules_with_heavy(s.env.V2Engine)
    local decoded = strat_env.scars.open_book(scars_book, strat_env.scarsData)
    local stored = assert(strat_env.scars.resolve_field(decoded, 38, 1), 'stored 38:1 grid present')
    for _, cell in pairs(stored.cells) do
        check(cell.wood == 0, 'default wide Pimprez recording leaves cell.wood == 0')
    end
    local plan = strat_env.scars.plan_placements(stored, strat_env.scarsData)
    check(
        stored.cells['4,6'] ~= nil and stored.cells['13,5'] ~= nil,
        'both dry (4,6) and wet (13,5) recorded in stored 38:1 grid'
    )
    check(
        #plan.woods == 0 and #plan.patches == 1 and #plan.craters == 1,
        'real wet_cells draws dry (4,6) only and plans 0 woods (wet 13,5 suppressed)'
    )
    check(
        plan.patches[1].c == 4 and plan.patches[1].r == 6 and plan.craters[1].c == 4 and plan.craters[1].r == 6,
        'drawn patch and crater belong strictly to dry Flag A (4,6)'
    )

    -- Snapshot df.sc.b1 for gated visual hook checks before Battle 2 mutates kv.
    local seed_b1 = kv.data['df.sc.b1']

    -- Battle 2: cross-approach return (e.g. 23->38:1) matches the same 38:1 df.sc.b1 at PRE_BATTLE.
    kv.set = orig_set
    local s2 = build_tactical_harness({
        profile = 'pimprez',
        kv = kv,
        ticket = 'DF_2_42',
        mutate_depth = function(d)
            d.routes[38].source = 23
        end,
    })
    s2.phase('PRE_BATTLE')
    check(
        has_log(s2.logs, 'Scars match 38:1 cells=2 battles=1'),
        'cross-approach return matches 38:1 pre-Begin'
    )
    check(
        has_log(s2.logs, 'Scars hooks absent or declined; running fail-open record-only'),
        'return stays dormant'
    )
    check(
        has_log(
            s2.logs,
            'HEAVY_RETURN prebegin region=38 depth=1 transport=matched close=replace retained=2'
                .. ' wood_cells=0 plan=1/1/0 batch=declined active=0 committed=0'
                .. ' sent=0/0/0 ticket=DF_2_42'
        ),
        'Battle 2 cross-approach prebegin logs transport=matched with 1/1/0 wet-filtered plan'
    )
    check(
        has_log(s2.logs, 'HEAVY_RETURN retained total=2 shown=2 omitted=0 ticket=DF_2_42 cells=4,6:2 13,5:1'),
        'Battle 2 retained logs both dry (4,6) and wet (13,5)'
    )
    check(
        has_log(s2.logs, 'HEAVY_RETURN plan kind=patch total=1 shown=1 omitted=0 ticket=DF_2_42 items=4,6@'),
        'Battle 2 plan draws dry (4,6) patch only'
    )
    check(
        has_log(s2.logs, 'HEAVY_RETURN plan kind=crater total=1 shown=1 omitted=0 ticket=DF_2_42 items=4,6@')
            and not has_log(s2.logs, '13,5@'),
        'Battle 2 plan draws dry (4,6) crater only and suppresses wet (13,5)'
    )
    finish_battle_without_ticks(s2, 'return wrap_cache forwards return')
    check(
        has_log(s2.logs, 'Scars close 38:1 cells=2 impacts=0 mode=replace written=true'),
        'replace mode close'
    )
    check(
        has_log(s2.logs, 'HEAVY_RETURN close region=38 depth=1 scans=0 recorded=0 ')
            and has_log(
                s2.logs,
                'impacts=0 cells=2 end_written=1 ticket=DF_2_42 impact_logged=0 impact_omitted=0'
            ),
        'return close keeps 2 cells with 0 new impacts'
    )
    check(
        has_log(s2.logs, 'HEAVY_RETURN close_cells total=2 shown=2 omitted=0 ticket=DF_2_42 cells=4,6:2 13,5:1'),
        'Battle 2 close_cells logs exact sorted cells'
    )
    test_pimprez_visual_hooks_gated_pre_begin(seed_b1)
    test_raw_link_scars_masking_and_incomplete_hooks(seed_b1)
    test_pimprez_transport_and_batch_states(seed_b1)
    test_pimprez_dry_a_vs_wet_and_caps()
    test_pimprez_boundary_cells_and_impact_cap()
    test_pimprez_observer_failure_isolation()
end

local function test_pimprez_silent_noop_matrix()
    assert_silent_noop('pimprez_exclude_40_2_hardecourt', {
        profile = 'pimprez',
        region = 40,
        depth = 2,
        instance = 'V2_PERONNE_D1_HARDECOURT_1916',
        ticket = 'DF_2_50',
    })
    assert_silent_noop('pimprez_exclude_38_2_ourscamps', {
        profile = 'pimprez',
        region = 38,
        depth = 2,
        instance = 'V2_NOYON_D1_OURSCAMPS_1916',
        ticket = 'DF_2_51',
    })
    assert_silent_noop('pimprez_exclude_allied_held_reversed', {
        profile = 'pimprez',
        attacking = false,
        ticket = 'DF_2_52',
    })
    assert_silent_noop('pimprez_exclude_standard_frame', {
        profile = 'pimprez',
        ticket = 'DF_2_53',
        mutate_depth = function(d)
            d.routes[38].frame = 'standard'
        end,
    })
    assert_silent_noop('pimprez_exclude_missing_frame', {
        profile = 'pimprez',
        ticket = 'DF_2_54',
        mutate_depth = function(d)
            d.routes[38].frame = nil
        end,
    })
    assert_silent_noop('pimprez_exclude_missing_ticket', { profile = 'pimprez', ticket = false })
    assert_silent_noop('pimprez_exclude_noncanonical_ticket', { profile = 'pimprez', ticket = 'T38_1_LIVE' })
    assert_silent_noop('pimprez_exclude_drained_without_peek', {
        profile = 'pimprez',
        ticket = 'DF_2_55',
    }, function(s)
        s.drain_survey()
    end)
    assert_silent_noop('pimprez_exclude_reload', { profile = 'pimprez', is_load = true, ticket = 'DF_2_56' })
    assert_silent_noop('pimprez_exclude_skirmish', {
        profile = 'pimprez',
        campaign = false,
        ticket = 'DF_2_57',
    })
    assert_silent_noop('pimprez_exclude_unconfirmed_locate', {
        profile = 'pimprez',
        break_locate = 'error',
        ticket = 'DF_2_58',
    })
end

local function run_suite(mode)
    check(mode == 'all' or mode == 'hardecourt' or mode == 'pimprez', 'unknown mode: ' .. tostring(mode))
    test_install_contract(mode)
    if mode == 'all' or mode == 'hardecourt' then
        test_40_2_peek_consume_prebattle_roundtrip()
        test_40_2_prebattle_before_peek_order()
        test_silent_noop_matrix()
        test_timer_failures_and_scan_faults()
        local _, hc_link = run_raw_link_probe('hardecourt', nil, 'DF_2_59', nil)
        check(hc_link ~= nil and hc_link.Scars_Begin == nil, 'Hardecourt mode masks raw link Scars_*')
    end
    if mode == 'all' or mode == 'pimprez' then
        test_pimprez_38_1_record_return_and_cross_approach_match()
        test_pimprez_silent_noop_matrix()
    end
    print('test_heavy_return (' .. mode .. '): PASS')
end

run_suite(test_mode)
