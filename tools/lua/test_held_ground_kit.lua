-- Offline verification of tools/lua/V2_TESTHeldGround.lua (Battle 1 setup vs Battle 2 pass-through).
local script_path = (arg and arg[1]) or 'tools/lua/V2_TESTHeldGround.lua'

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

local function run_case(opts)
    local logs, flips, phases, scheduled, stopped = {}, {}, {}, {}, {}
    local p_allied = { name = 'allied', human = opts.allied_human == true }
    local p_german = { name = 'german', human = opts.german_human ~= false }
    local cp_a1 = not opts.missing_a1 and { name = 'CAPTURE_POINT_ALLIED_01_000' } or nil
    local cp_g1 = not opts.missing_g1 and { name = 'CAPTURE_POINT_GERMAN_01_000' } or nil
    local armed_flag = false
    local side_a = opts.german_side_a and { FactionRef = 'Faction2', PlayerRef = p_german }
        or { FactionRef = 'Faction1', PlayerRef = p_allied }
    local side_b = opts.german_side_a and { FactionRef = 'Faction1', PlayerRef = p_allied }
        or { FactionRef = 'Faction2', PlayerRef = p_german }
    local env = {
        type = type,
        pcall = pcall,
        tostring = tostring,
        PG = { IsLoad = opts.is_load == true },
        MapData = {
            CurrentModeStringCheck = opts.mode or 'CAMPAIGN',
            SideAInfo = side_a,
            SideBInfo = side_b,
        },
        Phase01_ObjectiveObjects = {
            MainObjective = { main_timer_count = opts.timer or 1800 },
        },
        V2Engine = {
            Log = function(_, text)
                logs[#logs + 1] = text
                return true
            end,
            KV_Get = not opts.missing_kv_get and function(key)
                if opts.kv_error then
                    error('kv_unavailable', 0)
                end
                if opts.kv_err_ret then
                    return nil, 'ERR_KV_LOCKED'
                end
                if key == 'df.hg.19.2' then
                    return opts.saved_hg
                end
                return nil
            end or nil,
        },
        PGGame = {
            Get_Object_By_Name = function(name)
                if name == 'CAPTURE_POINT_ALLIED_01_000' then
                    return cp_a1
                end
                if name == 'CAPTURE_POINT_GERMAN_01_000' then
                    return cp_g1
                end
                return nil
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
                flips[#flips + 1] = { cp = ref.name, player = player.name }
            end,
        },
        Create_Timer = not opts.missing_timer_api and function()
            return opts.nil_timer_handle and nil or { kind = 'timer' }
        end or nil,
        Start_Timer = not opts.missing_timer_api and function(handle, repeating, seconds, cb)
            scheduled[#scheduled + 1] = {
                handle = handle,
                repeating = repeating,
                seconds = seconds,
                cb = cb,
            }
        end or nil,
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
            return opts.instance or 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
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
        require = function(name)
            check(name == 'MapScripts.V2_MarchOrders', 'only imports V2_MarchOrders')
            return function()
                return armed_flag
            end
        end,
    }
    local chunk = assert(loadfile(script_path))
    setfenv(chunk, env)
    chunk()
    local r1 = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    local r2 = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    local flips_before_timer = #flips
    if opts.early_exit then
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_POST_BATTLE' })
    end
    for _, t in ipairs(scheduled) do
        t.cb()
    end
    return {
        r1 = r1,
        r2 = r2,
        flips_before_timer = flips_before_timer,
        scheduled = scheduled,
        stopped = stopped,
        timer = env.Phase01_ObjectiveObjects.MainObjective.main_timer_count,
        flips = flips,
        logs = logs,
        phases = phases,
    }
end

local function test_battle1_and_battle2()
    -- 1a. Battle 1 (no saved df.hg.19.2; never calls Get_Current_Front_Battle_Count)
    local b1 = run_case({})
    check(b1.r1 == 'stock_ok' and b1.r2 == 'stock_ok', 'forwards stock phase handler return values')
    check(b1.timer == 45, 'Battle 1 shortens timer to 45 s')
    check(
        b1.flips_before_timer == 0
            and #b1.scheduled == 1
            and b1.scheduled[1].repeating == false
            and b1.scheduled[1].seconds == 41,
        'Battle 1 schedules one-shot live timer at 41 s (4 s positive stock time before 00:00)'
    )
    check(
        #b1.flips == 2
            and b1.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000'
            and b1.flips[1].player == 'german'
            and b1.flips[2].cp == 'CAPTURE_POINT_GERMAN_01_000'
            and b1.flips[2].player == 'allied',
        'Battle 1 flips A1->german and G1->allied at 41 s (3-3 draw, HQs untouched)'
    )

    -- 1b. Battle 1 real Central Powers layout (human SideA=Faction2, AI SideB=Faction1)
    local b1_cp = run_case({ german_side_a = true })
    check(
        b1_cp.timer == 45 and b1_cp.flips_before_timer == 0 and #b1_cp.flips == 2,
        'Central Powers SideA=Faction2 layout flips both flank CPs at 41 s'
    )
    check(
        b1_cp.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000' and b1_cp.flips[1].player == 'german',
        'CP SideA layout assigns A1 to german'
    )

    -- 2. Battle 2 (df.hg.19.2 exists — whether same border or Metz->Verdun): 100% silent pass-through
    local b2 = run_case({ german_side_a = true, saved_hg = 'HG1:DF_7_2:19:2:...' })
    check(
        b2.timer == 1800 and #b2.scheduled == 0 and #b2.flips == 0 and #b2.logs == 0,
        'Battle 2 with df.hg.19.2 present stays 100% silent regardless of border count'
    )

    -- 2b. Early battle exit disarms timer via Stop_Timer and delayed callback never flips
    local early = run_case({ german_side_a = true, early_exit = true })
    check(
        #early.scheduled == 1
            and #early.stopped == 1
            and early.stopped[1] == early.scheduled[1].handle
            and #early.flips == 0,
        'early exit disarms timer and delayed callback never flips'
    )
end

local function test_refusals_and_ineligible()
    -- 3. Refusal stop logs: unarmed Begin, missing CP, seat mismatch, non-1800 timer, timer API, KV fault
    local unarmed = run_case({ armed = false })
    check(
        #unarmed.flips == 0
            and has_log(unarmed.logs, 'HG TEST stop reason=unarmed need=precache_armed got=false'),
        'unarmed Begin logs canonical stop reason'
    )
    local missing = run_case({ missing_a1 = true })
    check(
        #missing.flips == 0
            and has_log(missing.logs, 'HG TEST stop reason=missing_cp need=a1_and_g1 got=nil,g1'),
        'missing CP logs canonical stop reason'
    )
    local bad_seats = run_case({ allied_human = true, german_human = false })
    check(
        #bad_seats.flips == 0
            and has_log(bad_seats.logs, 'HG TEST stop reason=seats need=human_f2_ai_f1 got=mismatch'),
        'seat mismatch logs canonical stop reason'
    )
    local bad_timer = run_case({ timer = 900 })
    check(
        #bad_timer.flips == 0 and has_log(bad_timer.logs, 'HG TEST stop reason=timer need=1800 got=900'),
        'non-1800 timer logs canonical stop reason'
    )
    local no_timer_api = run_case({ missing_timer_api = true })
    check(
        #no_timer_api.flips == 0
            and has_log(
                no_timer_api.logs,
                'HG TEST stop reason=timer_api need=Create_Timer+Start_Timer got=missing'
            ),
        'missing timer API fails closed'
    )
    local kv_fault = run_case({ kv_error = true })
    check(
        kv_fault.timer == 1800
            and #kv_fault.flips == 0
            and has_log(kv_fault.logs, 'HG TEST stop reason=kv_read need=nil_or_packet got=kv_unavailable'),
        'KV read throw fails closed without arming Battle 1'
    )
    local kv_err = run_case({ kv_err_ret = true })
    check(
        kv_err.timer == 1800
            and #kv_err.flips == 0
            and has_log(kv_err.logs, 'HG TEST stop reason=kv_read need=nil_or_packet got=ERR_KV_LOCKED'),
        'KV read error return fails closed without arming Battle 1'
    )
    local no_kv = run_case({ missing_kv_get = true })
    check(
        no_kv.timer == 1800
            and #no_kv.flips == 0
            and has_log(no_kv.logs, 'HG TEST stop reason=kv_api need=V2Engine.KV_Get got=nil'),
        'missing V2Engine.KV_Get fails closed without arming Battle 1'
    )
    for _, bad_val in ipairs({ '', 123, false }) do
        local bad_kv = run_case({ saved_hg = bad_val })
        check(
            bad_kv.timer == 1800
                and #bad_kv.flips == 0
                and has_log(
                    bad_kv.logs,
                    'HG TEST stop reason=kv_value need=nil_or_nonempty_string got=' .. type(bad_val)
                ),
            'malformed KV_Get value fails closed without arming Battle 1'
        )
    end

    -- 4. Reload, wrong map, wrong region: silent pass-through
    for _, bad in ipairs({
        { is_load = true },
        { instance = 'V2_VERDUN_D2_BEAUMONT_1916' },
        { region = 32 },
    }) do
        local res = run_case(bad)
        check(#res.flips == 0 and #res.logs == 0, 'ineligible case flips and logs nothing')
    end
end

test_battle1_and_battle2()
test_refusals_and_ineligible()
print('test_held_ground_kit: PASS')
