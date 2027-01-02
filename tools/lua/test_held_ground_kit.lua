-- Offline verification of tools/lua/V2_TESTHeldGround.lua (Battle 1 setup, 1 s settle wrap,
-- failure/duplicate-callback single-call guards, Battle 2 pass-through, and real March freeze/store).
local script_path = (arg and arg[1]) or 'tools/lua/V2_TESTHeldGround.lua'
local HGData =
    assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/held_groundData.lua'), 'load HGData')
local HG = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/held_ground.lua'), 'load HG')
local V2HG = assert(dofile('mod/Data/luaversions/current/lua/V2/V2_HeldGround.lua'), 'load V2HG')
local Util = assert(dofile('mod/Data/luaversions/current/lua/V2/Util.lua'), 'load Util')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'

local function check(ok, msg)
    if not ok then
        error('FAIL: ' .. tostring(msg), 2)
    end
end

local function has_log(logs, needle)
    for _, line in ipairs(logs) do
        if line == needle then
            return true
        end
    end
    return false
end

local function has_log_prefix(logs, prefix)
    for _, line in ipairs(logs) do
        if line:sub(1, #prefix) == prefix then
            return true
        end
    end
    return false
end

local function count_logs(logs, needle)
    local n = 0
    for _, line in ipairs(logs) do
        if line == needle then
            n = n + 1
        end
    end
    return n
end

local function make_kv_getter(opts)
    if opts.missing_kv_get then
        return nil
    end
    return function(key)
        if opts.kv_error then
            error('kv_unavailable', 0)
        end
        if opts.kv_err_ret then
            return nil, 'ERR_KV_LOCKED'
        end
        if opts.kv_table then
            return opts.kv_table[key]
        end
        if key == 'df.hg.19.2' then
            return opts.saved_hg
        end
        if key == 'df.in' then
            return opts.ticket
        end
        return nil
    end
end

local function make_timer_api(opts, scheduled)
    if opts.missing_timer_api then
        return nil, nil
    end
    local function create_t()
        return not opts.nil_timer_handle and { kind = 'timer' } or nil
    end
    local function start_t(handle, repeating, seconds, cb)
        scheduled[#scheduled + 1] = { handle = handle, repeating = repeating, seconds = seconds, cb = cb }
        if opts.start_timer_error then
            error('start_timer_failed', 0)
        end
    end
    return create_t, start_t
end

local function make_factions(opts)
    local p_allied =
        { id = 101, name = 'allied', human = opts.allied_human == true, team = 1, faction = 'Faction1' }
    local p_german =
        { id = 102, name = 'german', human = opts.german_human ~= false, team = 2, faction = 'Faction2' }
    local side_a = { FactionRef = 'Faction1', PlayerRef = p_allied, TeamRef = 1 }
    local side_b = { FactionRef = 'Faction2', PlayerRef = p_german, TeamRef = 2 }
    if opts.german_side_a then
        side_a, side_b = side_b, side_a
    end
    return side_a, side_b
end

local function make_signed_hg(ticket, flags, holder)
    return HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = holder or 'F1',
        hq_fell = false,
        flags = flags,
    }, HGData)
end

local function make_struct_factory(opts, owners, side_a, side_b, created)
    if opts.missing_create_struct then
        return nil
    end
    local next_id = 500
    return function(player, kind, x, y, facing, pop, persist)
        -- Reproduce stock P233e territory ownership gate: German build inside A1 requires A1=F2
        if owners.CAPTURE_POINT_ALLIED_01_000 ~= 2 or opts.create_refuse_nil then
            return nil
        end
        if opts.create_refuse then
            return nil, 'blocked_terrain'
        end
        next_id = next_id + 1
        local rec = {
            id = next_id,
            valid = true,
            owner = opts.wrong_owner and (player == side_a.PlayerRef and side_b.PlayerRef or side_a.PlayerRef)
                or player,
            kind = opts.wrong_kind or kind,
            x = x + (opts.shift_x or 0),
            y = y,
            facing = facing,
            pop = pop,
            persist = persist,
            cap = opts.wrong_cap or 2,
            occ = opts.wrong_occ or 0,
        }
        created[#created + 1] = rec
        return rec
    end
end

local function make_probe_fn(opts, owners, fog_state)
    if opts.no_probe then
        return nil
    end
    return function(_, pid, _, _, _)
        if owners.CAPTURE_POINT_ALLIED_01_000 ~= 2 or pid ~= 102 then
            return false, 'Failed Additional Constraint', 13
        end
        if fog_state.lag then
            return false, 'Fog Visibility Failure', 10
        end
        if opts.probe_refuse then
            return false, opts.probe_refuse, opts.probe_code or 10
        end
        return true, 'Success', 0
    end
end

local function fire_timers(scheduled, from_idx, to_idx, twice)
    for i = from_idx, to_idx do
        scheduled[i].cb()
        if twice then
            scheduled[i].cb()
        end
    end
end

local function run_case(opts)
    local logs, flips, phases, scheduled, stopped, created = {}, {}, {}, {}, {}, {}
    local owners = { CAPTURE_POINT_ALLIED_01_000 = 1, CAPTURE_POINT_GERMAN_01_000 = 2 }
    local pending_owners = {}
    local cp_a1 = not opts.missing_a1 and { name = 'CAPTURE_POINT_ALLIED_01_000' } or nil
    local cp_g1 = not opts.missing_g1 and { name = 'CAPTURE_POINT_GERMAN_01_000' } or nil
    local armed_flag = false
    local complete_calls, complete_args = 0, nil
    local side_a, side_b = make_factions(opts)
    local create_t, start_t = make_timer_api(opts, scheduled)
    local fog_state = { lag = opts.defer_fog_once == true }
    local create_struct = make_struct_factory(opts, owners, side_a, side_b, created)
    local probe_fn = make_probe_fn(opts, owners, fog_state)
    local objective_calls = 0
    local env = {
        type = type,
        pcall = pcall,
        tostring = tostring,
        ipairs = ipairs,
        math = math,
        select = select,
        unpack = unpack,
        PG = { IsLoad = opts.is_load == true },
        MapData = { CurrentModeStringCheck = opts.mode or 'CAMPAIGN', SideAInfo = side_a, SideBInfo = side_b },
        Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = opts.timer or 1800 } },
        V2Engine = {
            Log = function(_, text)
                logs[#logs + 1] = text
                return true
            end,
            KV_Get = make_kv_getter(opts),
            Check_Structure_Placement = probe_fn,
        },
        PGGame = {
            Get_Object_By_Name = function(name)
                if name == 'CAPTURE_POINT_ALLIED_01_000' then
                    return cp_a1
                end
                return name == 'CAPTURE_POINT_GERMAN_01_000' and cp_g1 or nil
            end,
            Get_Capture_Point_Owning_Team = function(ref)
                return owners[ref.name]
            end,
            Is_Object_Valid = function(ref)
                return ref and ref.valid == true
            end,
            Get_Object_ID = function(ref)
                return ref.id
            end,
            Get_Object_Type_Name = function(ref)
                return ref.kind
            end,
            Get_Object_Owner_Player = function(ref)
                return ref.owner
            end,
            Get_Player_Faction = function(p)
                return p.faction
            end,
            Get_Object_X = function(ref)
                return ref.x
            end,
            Get_Object_Y = function(ref)
                return ref.y
            end,
            Get_Terrain_Region_Bits_At_Location = function(x, _)
                if opts.tip_outside and x < -10500 then
                    return 0
                end
                return 1048576
            end,
            Get_Terrain_Region_Name = function(bit)
                return bit == 20 and 'Capturable_Region_Allied_01' or nil
            end,
            Get_Trench_Max_Occupation = function(ref)
                return ref.cap
            end,
            Get_Trench_Occupation = function(ref, _)
                return ref.occ
            end,
        },
        PGServer = {
            Get_Current_Defender_Strategic_Region = function()
                return opts.region or 19
            end,
            Get_Current_Front_Battle_Count = function()
                error('V2_TESTHeldGround must not read border battle_count', 0)
            end,
            Set_Capture_Point_Owning_Team = function(ref, player)
                if opts.flip_error then
                    error('flip_c_failed', 0)
                end
                flips[#flips + 1] = { cp = ref.name, player = player.name }
                if opts.delayed_owner then
                    pending_owners[ref.name] = player.team
                else
                    owners[ref.name] = player.team
                end
            end,
            Request_Create_Structure = create_struct,
        },
        Create_Timer = create_t,
        Start_Timer = start_t,
        Stop_Timer = function(handle)
            stopped[#stopped + 1] = handle
        end,
        Get_Is_Campaign = function()
            return opts.is_campaign ~= false
        end,
        Get_Is_Human_Attacker = function()
            return opts.human_attacker ~= false
        end,
        Get_Instance_Name = function()
            return opts.instance or VERDUN_D1
        end,
        Is_Player_Human = function(p)
            return p.human
        end,
        GamePhaseStarted_Handler = function(data)
            phases[#phases + 1] = data.PhaseName
            if data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
                armed_flag = opts.armed ~= false
            end
            return 'stock_ok'
        end,
        SetObjectiveText = function(...)
            objective_calls = objective_calls + 1
            return 'obj_ok', ...
        end,
        MainObjectiveTimerComplete = function(...)
            complete_calls = complete_calls + 1
            complete_args = { ... }
            return 'ended_ok'
        end,
        require = function(name)
            if name == 'MapScripts.V2_MarchOrders' then
                return function()
                    return armed_flag
                end
            end
            if name == 'V2.Mechanics.held_ground' then
                return HG
            end
            if name == 'V2.Mechanics.held_groundData' then
                return HGData
            end
            error('unexpected require: ' .. tostring(name))
        end,
    }
    local chunk = assert(loadfile(script_path), 'load V2_TESTHeldGround')
    setfenv(chunk, env)
    chunk()
    local r1 = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    local pre_timers = #scheduled
    local r_obj = opts.objective_before_fixture and env.SetObjectiveText() or nil
    fog_state.lag = false
    fire_timers(scheduled, 1, pre_timers, opts.fire_timer_twice)
    if not opts.objective_before_fixture then
        r_obj = env.SetObjectiveText()
    end
    local r2 = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    local flips_before_complete, scheduled_before_complete = #flips, #scheduled
    local r_end = env.MainObjectiveTimerComplete('tok', 7)
    if opts.second_complete then
        env.MainObjectiveTimerComplete('tok2', 8)
    end
    local complete_before_timer = complete_calls
    if opts.early_exit then
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_POST_BATTLE' })
    end
    for cp_name, team in pairs(pending_owners) do
        owners[cp_name] = team
    end
    fire_timers(scheduled, pre_timers + 1, #scheduled, opts.fire_timer_twice)
    return {
        r1 = r1,
        r_obj = r_obj,
        r2 = r2,
        objective_calls = objective_calls,
        r_end = r_end,
        flips_before_complete = flips_before_complete,
        scheduled_before_complete = scheduled_before_complete,
        complete_before_timer = complete_before_timer,
        complete_calls = complete_calls,
        complete_args = complete_args,
        scheduled = scheduled,
        stopped = stopped,
        timer = env.Phase01_ObjectiveObjects.MainObjective.main_timer_count,
        flips = flips,
        created = created,
        logs = logs,
        phases = phases,
    }
end

local function test_battle1_immediate_and_delayed()
    -- 1a. Immediate owner update: flips inside MainObjectiveTimerComplete, waits 1 s, reads back twice, ends once
    local b1 = run_case({})
    check(b1.r1 == 'stock_ok' and b1.r2 == 'stock_ok', 'forwards stock phase handler return values')
    check(b1.timer == 45, 'Battle 1 shortens timer to 45 s')
    check(
        b1.flips_before_complete == 0 and b1.scheduled_before_complete == 0,
        'Battle 1 waits until MainObjectiveTimerComplete before flipping or starting settle timer'
    )
    check(
        #b1.scheduled == 1 and b1.scheduled[1].seconds == 1 and b1.scheduled[1].repeating == false,
        'Battle 1 schedules one-shot 1 s settle timer inside MainObjectiveTimerComplete'
    )
    check(b1.complete_before_timer == 0 and b1.complete_calls == 1, 'prior complete runs once after settle')
    check(
        b1.complete_args[1] == 'tok' and b1.complete_args[2] == 7,
        'prior complete forwards original arguments'
    )
    check(
        #b1.flips == 2
            and b1.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000'
            and b1.flips[1].player == 'german'
            and b1.flips[2].cp == 'CAPTURE_POINT_GERMAN_01_000'
            and b1.flips[2].player == 'allied',
        'Battle 1 flips A1->german and G1->allied'
    )
    check(
        has_log(b1.logs, 'HG TEST battle1 read1 A1=F2 G1=F1')
            and has_log(b1.logs, 'HG TEST battle1 read2 A1=F2 G1=F1'),
        'immediate owner write logs F2/F1 on both read1 and read2'
    )

    -- 1b. Central Powers SideA layout with 1-tick-delayed owner update: read1 sees old, read2 sees new
    local b1_late = run_case({ german_side_a = true, delayed_owner = true })
    check(b1_late.complete_before_timer == 0 and b1_late.complete_calls == 1, 'delayed case ends once')
    check(
        has_log(b1_late.logs, 'HG TEST battle1 read1 A1=F1 G1=F2')
            and has_log(b1_late.logs, 'HG TEST battle1 read2 A1=F2 G1=F1'),
        '1-tick-delayed owner write logs old owners at read1 and flipped owners at read2'
    )
end

local function test_single_call_guards_and_fallbacks()
    -- 2a. Timer callback firing twice + duplicate MainObjectiveTimerComplete: stock end runs exact once
    local dup = run_case({ german_side_a = true, fire_timer_twice = true, second_complete = true })
    check(dup.complete_calls == 1, 'double-firing timer and duplicate trigger call prior complete once')
    check(count_logs(dup.logs, 'HG TEST battle1 read2 A1=F2 G1=F1') == 1, 'read2 logged once on double fire')

    -- 2b. Failed Start_Timer whose late callback still fires later: immediate fallback runs once, late cb ignored
    local late_fail = run_case({ german_side_a = true, start_timer_error = true })
    check(
        late_fail.complete_before_timer == 1 and late_fail.complete_calls == 1,
        'failed Start_Timer falls back immediately and ignores late callback'
    )
    check(
        has_log(late_fail.logs, 'HG TEST stop reason=schedule_error need=ok got=start_timer_failed')
            and count_logs(late_fail.logs, 'HG TEST battle1 read2 A1=F2 G1=F1') == 0,
        'failed Start_Timer logs schedule_error and suppresses late read2'
    )

    -- 2c. Flip throw falls back immediately to prior complete once
    local flip_fail = run_case({ flip_error = true })
    check(flip_fail.complete_before_timer == 1 and flip_fail.complete_calls == 1, 'flip throw ends battle once')
    check(
        has_log(flip_fail.logs, 'HG TEST stop reason=flip_error need=ok got=flip_c_failed'),
        'flip throw logs canonical flip_error'
    )
end

local function test_battle2_and_early_exit()
    -- 3a. Battle 2 with signed G1-only packet (no A1=F2): 100% silent transparent pass-through
    local g1_only = make_signed_hg('DF_7_2', { CAPTURE_POINT_GERMAN_01_000 = 'F1' })
    local b2 = run_case({ german_side_a = true, ticket = 'DF_7_2', saved_hg = g1_only })
    check(
        b2.timer == 1800 and #b2.scheduled == 0 and #b2.flips == 0 and #b2.created == 0 and #b2.logs == 0,
        'Battle 2 without A1=F2 stays 100% silent with zero fixture placements'
    )
    check(b2.complete_calls == 1 and b2.r_end == 'ended_ok', 'Battle 2 forwards MainObjectiveTimerComplete')

    -- 3b. Early battle exit before 1 s settle fires: Stop_Timer disarms and delayed cb never calls complete
    local early = run_case({ german_side_a = true, early_exit = true })
    check(#early.scheduled == 1 and #early.stopped == 1, 'early exit calls Stop_Timer once')
    check(
        early.stopped[1] == early.scheduled[1].handle and early.complete_calls == 0,
        'early exit disarms settle timer and suppresses delayed completion'
    )
end

local function test_battle2_fixture_immediate()
    local both = make_signed_hg('DF_7_2', {
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
    })
    -- Positive 1: signed A1=F2 flips A1->F2 first (passing territory gate), then places 3 FIRING_TRENCH_BASIC
    local ok = run_case({ german_side_a = true, ticket = 'DF_7_2', saved_hg = both })
    check(
        ok.timer == 1800 and ok.complete_calls == 1 and ok.r_obj == 'obj_ok' and ok.objective_calls == 1,
        'Battle 2 leaves clock, SetObjectiveText, and end untouched'
    )
    check(
        #ok.flips == 1
            and ok.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000'
            and ok.flips[1].player == 'german'
            and has_log(ok.logs, 'HG TEST battle2 flip A1=F2'),
        'Battle 2 fixture flips A1 to F2 before placement'
    )
    check(#ok.created == 3, 'Battle 2 places 3 TEST trenches inside A1 after flip')
    for _, w in ipairs(ok.created) do
        check(
            w.kind == 'FIRING_TRENCH_BASIC'
                and w.owner.faction == 'Faction2'
                and w.facing == 269.97802734375
                and w.pop == false
                and w.persist == true,
            'each TEST trench uses stock FIRING_TRENCH_BASIC north facing and (false, true)'
        )
    end
    check(
        has_log(
            ok.logs,
            'HG TEST battle2 fixture count=3 cap=6 type=FIRING_TRENCH_BASIC region=Capturable_Region_Allied_01'
        ),
        'Battle 2 fixture logs canonical count/cap/type/region receipt'
    )
end

local function test_battle2_fixture_deferred()
    local both = make_signed_hg('DF_7_2', {
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
    })
    -- Positive 2: 1-tick fog/territory lag on Check_Structure_Placement defers 0.5 s and places before SetObjectiveText
    local lag = run_case({ german_side_a = true, ticket = 'DF_7_2', saved_hg = both, defer_fog_once = true })
    check(
        #lag.scheduled == 1
            and lag.scheduled[1].seconds == 0.5
            and lag.scheduled[1].repeating == false
            and has_log(lag.logs, 'HG TEST battle2 defer detail=Fog Visibility Failure:10'),
        'transient Fog Visibility Failure defers 0.5 s before SetObjectiveText'
    )
    check(
        #lag.created == 3
            and has_log(
                lag.logs,
                'HG TEST battle2 fixture count=3 cap=6 type=FIRING_TRENCH_BASIC region=Capturable_Region_Allied_01'
            ),
        'deferred 0.5 s timer places all 3 verified TEST trenches before SetObjectiveText'
    )
end

local function test_battle2_fixture_controls()
    local both = make_signed_hg('DF_7_2', {
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
    })
    -- Negative: SetObjectiveText fires before 0.5 s timer -> disarms cleanly and logs fixture_late
    local late = run_case({
        german_side_a = true,
        ticket = 'DF_7_2',
        saved_hg = both,
        defer_fog_once = true,
        objective_before_fixture = true,
    })
    check(
        #late.created == 0
            and #late.stopped == 1
            and has_log(late.logs, 'HG TEST stop reason=fixture_late need=pre_objective got=objective_seen'),
        'SetObjectiveText disarms late deferred fixture timer cleanly'
    )

    -- Negative: nil create_struct with probe available logs exact engine placement reason:code (not opaque nil)
    local probed = run_case({
        german_side_a = true,
        ticket = 'DF_7_2',
        saved_hg = both,
        create_refuse_nil = true,
        probe_refuse = 'Fog Visibility Failure',
        probe_code = 10,
        defer_fog_once = true,
    })
    check(
        #probed.created == 0
            and has_log(
                probed.logs,
                'HG TEST stop reason=fixture_create need=valid_ref got=Fog Visibility Failure:10'
            ),
        'nil Request_Create_Structure logs exact Check_Structure_Placement reason:code'
    )

    -- Negative controls: unsigned packet, missing/wrong ticket, wrong holder, missing CP, unflipped owner,
    -- create/type/owner/footprint/cap/occ/api refusals
    local wrong_holder = make_signed_hg('DF_7_2', { CAPTURE_POINT_ALLIED_01_000 = 'F2' }, 'F2')
    local cases = {
        {
            opts = { saved_hg = 'plain_string', ticket = 'DF_7_2' },
            prefix = 'HG TEST stop reason=fixture_packet',
        },
        { opts = { saved_hg = both }, prefix = 'HG TEST stop reason=fixture_ticket' },
        { opts = { saved_hg = both, ticket = 'DF_WRONG' }, prefix = 'HG TEST stop reason=fixture_packet' },
        {
            opts = { saved_hg = wrong_holder, ticket = 'DF_7_2' },
            prefix = 'HG TEST stop reason=fixture_packet',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', missing_a1 = true },
            prefix = 'HG TEST stop reason=fixture_cp',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', delayed_owner = true },
            prefix = 'HG TEST stop reason=fixture_owner need=2 got=1',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', create_refuse = true },
            prefix = 'HG TEST stop reason=fixture_create',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', wrong_kind = 'FIRING_TRENCH_BASIC_02' },
            prefix = 'HG TEST stop reason=fixture_type',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', wrong_owner = true },
            prefix = 'HG TEST stop reason=fixture_faction',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', shift_x = 40 },
            prefix = 'HG TEST stop reason=fixture_footprint',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', tip_outside = true },
            prefix = 'HG TEST stop reason=fixture_footprint',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', wrong_cap = 1 },
            prefix = 'HG TEST stop reason=fixture_cap',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', wrong_occ = 1 },
            prefix = 'HG TEST stop reason=fixture_occ',
        },
        {
            opts = { saved_hg = both, ticket = 'DF_7_2', missing_create_struct = true },
            prefix = 'HG TEST stop reason=fixture_api',
        },
    }
    for _, tc in ipairs(cases) do
        tc.opts.german_side_a = true
        local res = run_case(tc.opts)
        check(
            has_log_prefix(res.logs, tc.prefix) and res.complete_calls == 1,
            'fixture control logs ' .. tc.prefix .. ' and keeps Battle 2 alive'
        )
    end
end

local function test_refusals()
    -- 4. Refusal stops still call prior complete immediately and once so the battle always ends
    local unarmed = run_case({ armed = false })
    check(
        #unarmed.flips == 0
            and unarmed.complete_calls == 1
            and has_log(unarmed.logs, 'HG TEST stop reason=unarmed need=precache_armed got=false'),
        'unarmed Begin logs canonical stop and ends battle once'
    )
    local missing = run_case({ missing_a1 = true })
    check(
        #missing.flips == 0
            and missing.complete_calls == 1
            and has_log(missing.logs, 'HG TEST stop reason=missing_cp need=a1_and_g1 got=nil,g1'),
        'missing CP logs canonical stop and ends battle once'
    )
    local bad_seats = run_case({ allied_human = true, german_human = false })
    check(
        #bad_seats.flips == 0
            and bad_seats.complete_calls == 1
            and has_log(bad_seats.logs, 'HG TEST stop reason=seats need=human_f2_ai_f1 got=mismatch'),
        'seat mismatch logs canonical stop and still forwards battle end'
    )
    local bad_timer = run_case({ timer = 900 })
    check(
        #bad_timer.flips == 0
            and bad_timer.complete_calls == 1
            and has_log(bad_timer.logs, 'HG TEST stop reason=timer need=1800 got=900'),
        'non-1800 timer logs canonical stop and still forwards battle end'
    )
    local no_timer_api = run_case({ missing_timer_api = true })
    check(
        no_timer_api.complete_before_timer == 1
            and no_timer_api.complete_calls == 1
            and has_log(
                no_timer_api.logs,
                'HG TEST stop reason=timer_api need=Create_Timer+Start_Timer got=missing'
            ),
        'missing timer API falls back immediately and ends battle once'
    )
    local nil_handle = run_case({ nil_timer_handle = true })
    check(
        nil_handle.complete_before_timer == 1
            and nil_handle.complete_calls == 1
            and has_log(nil_handle.logs, 'HG TEST stop reason=timer_handle need=userdata got=nil'),
        'nil timer handle falls back immediately and ends battle once'
    )
end

local function test_kv_faults_and_ineligible()
    local kv_fault = run_case({ kv_error = true })
    check(kv_fault.timer == 1800 and #kv_fault.flips == 0 and kv_fault.complete_calls == 1, 'KV throw pass')
    check(
        has_log(kv_fault.logs, 'HG TEST stop reason=kv_read need=nil_or_packet got=kv_unavailable'),
        'KV read throw logs kv_read'
    )
    local kv_err = run_case({ kv_err_ret = true })
    check(kv_err.timer == 1800 and #kv_err.flips == 0 and kv_err.complete_calls == 1, 'KV err pass')
    check(
        has_log(kv_err.logs, 'HG TEST stop reason=kv_read need=nil_or_packet got=ERR_KV_LOCKED'),
        'KV read error return logs kv_read'
    )
    local no_kv = run_case({ missing_kv_get = true })
    check(no_kv.timer == 1800 and #no_kv.flips == 0 and no_kv.complete_calls == 1, 'missing KV_Get pass')
    check(
        has_log(no_kv.logs, 'HG TEST stop reason=kv_api need=V2Engine.KV_Get got=nil'),
        'missing V2Engine.KV_Get logs kv_api'
    )
    for _, bad_val in ipairs({ '', 123, false }) do
        local bad_kv = run_case({ saved_hg = bad_val })
        check(bad_kv.timer == 1800 and #bad_kv.flips == 0 and bad_kv.complete_calls == 1, 'bad KV value pass')
        check(
            has_log(
                bad_kv.logs,
                'HG TEST stop reason=kv_value need=nil_or_nonempty_string got=' .. type(bad_val)
            ),
            'malformed KV_Get value logs kv_value'
        )
    end
    for _, bad in ipairs({
        { is_load = true },
        { instance = 'V2_VERDUN_D2_BEAUMONT_1916' },
        { region = 32 },
    }) do
        local res = run_case(bad)
        check(#res.flips == 0 and #res.logs == 0 and res.complete_calls == 1, 'ineligible stays silent')
    end
end

local function make_real_march_world(delayed_owner)
    local kv, logs, pending, settle_timers = {}, {}, {}, {}
    local p_german = { name = 'german', human = true, team = 2, faction = 'Faction2' }
    local p_allied = { name = 'allied', human = false, team = 1, faction = 'Faction1' }
    local side_a = { FactionRef = 'Faction2', PlayerRef = p_german, TeamRef = 2 }
    local side_b = { FactionRef = 'Faction1', PlayerRef = p_allied, TeamRef = 1 }
    local cps = {
        CAPTURE_POINT_ALLIED_01_000 = { id = 11, name = 'CAPTURE_POINT_ALLIED_01_000', team = 1 },
        CAPTURE_POINT_GERMAN_01_000 = { id = 12, name = 'CAPTURE_POINT_GERMAN_01_000', team = 2 },
        PLAYER_COMMAND_TRENCH = { id = 13, name = 'PLAYER_COMMAND_TRENCH', team = 1 },
        GERMAN_COMMAND_TRNCH = { id = 14, name = 'GERMAN_COMMAND_TRNCH', team = 2 },
    }
    local by_id = {}
    for _, cp in pairs(cps) do
        by_id[cp.id] = cp
    end
    local api = {}
    function api.Log(_, text)
        logs[#logs + 1] = text
        return true
    end
    function api.KV_Get(k)
        return kv[k]
    end
    function api.KV_Set(k, v)
        kv[k] = v
        return true
    end
    function api.KV_Del(k)
        local had = kv[k] ~= nil
        kv[k] = nil
        return had
    end
    local base_game = {
        Get_Object_By_Name = function(name)
            return cps[name]
        end,
        Get_Object_ID = function(obj)
            return obj.id
        end,
        Is_Object_Valid = function(obj)
            return obj ~= nil
        end,
        Get_Player_Faction = function(p)
            return p.faction
        end,
    }
    return {
        kv = kv,
        logs = logs,
        pending = pending,
        settle_timers = settle_timers,
        side_a = side_a,
        side_b = side_b,
        cps = cps,
        by_id = by_id,
        api = api,
        base_game = base_game,
        delayed_owner = delayed_owner,
    }
end

local function run_real_march_freeze_and_store(delayed_owner)
    local w = make_real_march_world(delayed_owner)
    local stock_calls, stock_arg, hg_spec = 0, nil, nil
    local env
    env = {
        type = type,
        pcall = pcall,
        pairs = pairs,
        ipairs = ipairs,
        tostring = tostring,
        assert = assert,
        error = error,
        print = function() end,
        select = select,
        unpack = unpack,
        PG = { IsLoad = false },
        MapData = {
            CurrentModeStringCheck = 'CAMPAIGN',
            SideAInfo = w.side_a,
            SideBInfo = w.side_b,
            MainTimer = { kind = 'main' },
        },
        Phase01_ObjectiveObjects = {
            MainObjective = { main_timer_count = 1800 },
            Bonus_02 = { Obj = 'designerTextListBoxrow2' },
        },
        V2Engine = {
            Log = w.api.Log,
            KV_Get = w.api.KV_Get,
            KV_Set = w.api.KV_Set,
            KV_Del = w.api.KV_Del,
            Get_Native_Recreate_Suppressed = function()
                return false
            end,
            Remove_Structure = function()
                return true
            end,
        },
        PGGame = {
            Get_Object_By_Name = w.base_game.Get_Object_By_Name,
            Get_Object_By_ID = function(id)
                return w.by_id[id]
            end,
            Get_Capture_Point_Owning_Team = function(ref)
                return ref.team
            end,
            Get_Object_Name = function(ref)
                return ref.name
            end,
            Collect_Objects_By_Type = function() end,
            Get_Terrain_Region_Bits_At_Location = function()
                return 0
            end,
            Get_Terrain_Region_Name = function()
                return nil
            end,
            Get_Nearest_Passable_Point = function(_, _, x, y)
                return true, x, y
            end,
            Get_Trench_Occupation = function()
                return 0
            end,
            Get_Trench_Max_Occupation = function()
                return 0
            end,
        },
        PGServer = {
            Get_Current_Defender_Strategic_Region = function()
                return 19
            end,
            Set_Capture_Point_Owning_Team = function(ref, player)
                if w.delayed_owner then
                    w.pending[ref.name] = player.team
                else
                    ref.team = player.team
                end
            end,
        },
        Misc = {
            ListBoxText_Set_Text = function() end,
            ListBoxText_Set_Hidden = function() end,
        },
        Create_Timer = function()
            return { kind = 't' }
        end,
        Start_Timer = function(handle, repeating, seconds, cb)
            if not repeating then
                w.settle_timers[#w.settle_timers + 1] = { handle = handle, seconds = seconds, cb = cb }
            end
        end,
        Stop_Timer = function() end,
        Get_Timer_Remaining_Time = function()
            return 0
        end,
        Get_Is_Campaign = function()
            return true
        end,
        Get_Is_Human_Attacker = function()
            return true
        end,
        Get_Instance_Name = function()
            return VERDUN_D1
        end,
        Is_Player_Human = function(p)
            return p.human
        end,
        GamePhaseStarted_Handler = function(_)
            return 'stock_ok'
        end,
        ServerTacticalStrategicScriptEvent_Handler = function() end,
        MainObjectiveTimerComplete = function(tok)
            stock_calls = stock_calls + 1
            stock_arg = tok
            return 'stock_done'
        end,
    }
    env.require = function(name)
        if name == 'MapScripts.V2_MarchOrders' then
            local march = assert(loadfile('tools/lua/return/V2_MarchOrders.lua'), 'load V2_MarchOrders')
            setfenv(march, env)
            return march()
        end
        if name == 'MapScripts.V2_FirstField' then
            return function(_, _, _, _, bind_hg)
                local spec = {}
                bind_hg(spec)
                hg_spec = spec
                return function()
                    return true
                end
            end
        end
        if name == 'MapScripts.V2_MarchRules' then
            return {}
        end
        if name == 'V2.V2_HeldGround' then
            return V2HG
        end
        error('unexpected require: ' .. tostring(name))
    end
    local chunk = assert(loadfile(script_path), 'load V2_TESTHeldGround')
    setfenv(chunk, env)
    chunk()
    assert(hg_spec ~= nil, 'real V2_MarchOrders bound V2_HeldGround')

    local senv = {
        held_ground_rt = V2HG,
        held_ground = HG,
        held_groundData = HGData,
        depthData = { routes = { [19] = { sites = { [2] = 'VERDUN_D1' } } } },
        rt = { util = Util },
        log = function(text)
            w.logs[#w.logs + 1] = text
            return true
        end,
    }
    local field = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
        holder = 'Faction1_Strategic',
    }
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    local drv = assert(
        hg_spec.open(senv, w.api, w.base_game, function()
            return field
        end, 'DF_REAL_1'),
        'open real HG driver'
    )
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    drv.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    env.MainObjectiveTimerComplete('end_tok')
    check(stock_calls == 0 and #w.settle_timers == 1, 'real March freeze waits for 1 s settle timer')
    for cp_name, team in pairs(w.pending) do
        w.cps[cp_name].team = team
    end
    w.settle_timers[1].cb()
    w.settle_timers[1].cb()
    check(stock_calls == 1 and stock_arg == 'end_tok', 'stock MainObjectiveTimerComplete runs once')
    drv.on_close()
    local hg_book = V2HG.standing_resume(senv, w.api, nil, 'DF_REAL_1', 'DF_REAL_2', field, 'return')
    V2HG.standing_publish(senv, w.api, 'DF_REAL_2', hg_book)
    return w
end

local function test_real_march_freeze_and_storage()
    for _, delayed in ipairs({ false, true }) do
        local w = run_real_march_freeze_and_store(delayed)
        local expect_read1 = delayed and 'HG TEST battle1 read1 A1=F1 G1=F2'
            or 'HG TEST battle1 read1 A1=F2 G1=F1'
        check(has_log(w.logs, expect_read1), 'real March read1 matches ownership timing')
        check(has_log(w.logs, 'HG TEST battle1 read2 A1=F2 G1=F1'), 'real March read2 sees both flipped flags')
        check(
            has_log_prefix(w.logs, 'HG freeze 19:2 reason=timer_complete count=2'),
            'real V2_MarchOrders decision freeze records count=2'
        )
        check(
            has_log(w.logs, 'HG close 19:2 frozen=true fallback=false count=2'),
            'real V2_HeldGround close keeps frozen count=2'
        )
        check(
            has_log_prefix(w.logs, 'HG store 19:2 count=2'),
            'real V2_HeldGround standing_resume persists count=2'
        )
        local decoded =
            assert(HG.decode_packet(w.kv['df.hg.b1'], 'DF_REAL_2', HGData), 'decode stored df.hg.b1')
        check(
            decoded.flags.CAPTURE_POINT_ALLIED_01_000 == 'F2'
                and decoded.flags.CAPTURE_POINT_GERMAN_01_000 == 'F1',
            'stored df.hg.b1 packet holds A1=F2 and G1=F1'
        )
        -- Feed standing_publish's packed df.hg.b1 directly into Battle 2 harness.
        local b2_kv = { ['df.in'] = 'DF_REAL_2', ['df.hg.b1'] = w.kv['df.hg.b1'] }
        local b2 = run_case({ german_side_a = true, kv_table = b2_kv })
        check(
            b2.timer == 1800
                and #b2.created == 3
                and has_log(
                    b2.logs,
                    'HG TEST battle2 fixture count=3 cap=6 type=FIRING_TRENCH_BASIC region=Capturable_Region_Allied_01'
                ),
            'Battle 2 harness detects packed df.hg.b1 and places fixture without shortening clock'
        )
    end
end

test_battle1_immediate_and_delayed()
test_single_call_guards_and_fallbacks()
test_battle2_and_early_exit()
test_battle2_fixture_immediate()
test_battle2_fixture_deferred()
test_battle2_fixture_controls()
test_refusals()
test_kv_faults_and_ineligible()
test_real_march_freeze_and_storage()
print('test_held_ground_kit: PASS')
