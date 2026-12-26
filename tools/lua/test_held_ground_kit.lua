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
    local logs, flips, phases = {}, {}, {}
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
                return opts.previous or 0
            end,
            Set_Capture_Point_Owning_Team = function(ref, player)
                flips[#flips + 1] = { cp = ref.name, player = player.name }
            end,
        },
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
    return {
        r1 = r1,
        r2 = r2,
        timer = env.Phase01_ObjectiveObjects.MainObjective.main_timer_count,
        flips = flips,
        logs = logs,
        phases = phases,
    }
end

local function test_battle1_and_battle2()
    -- 1a. Battle 1 (previous == 0) with SideA=Faction1, SideB=Faction2
    local b1 = run_case({ previous = 0 })
    check(b1.r1 == 'stock_ok' and b1.r2 == 'stock_ok', 'forwards stock phase handler return values')
    check(b1.timer == 45, 'Battle 1 shortens timer to 45 s')
    check(
        #b1.flips == 2
            and b1.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000'
            and b1.flips[1].player == 'german'
            and b1.flips[2].cp == 'CAPTURE_POINT_GERMAN_01_000'
            and b1.flips[2].player == 'allied',
        'Battle 1 flips A1->german and G1->allied (3-3 draw, HQs untouched)'
    )

    -- 1b. Battle 1 real Central Powers layout (human SideA=Faction2, AI SideB=Faction1)
    local b1_cp = run_case({ previous = 0, german_side_a = true })
    check(b1_cp.timer == 45 and #b1_cp.flips == 2, 'Central Powers SideA=Faction2 layout flips both flank CPs')
    check(
        b1_cp.flips[1].cp == 'CAPTURE_POINT_ALLIED_01_000' and b1_cp.flips[1].player == 'german',
        'CP SideA layout assigns A1 to german'
    )

    -- 2. Battle 2 (previous == 1): zero TEST actions, timer untouched, zero flips, zero logs
    local b2 = run_case({ previous = 1, german_side_a = true })
    check(b2.timer == 1800 and #b2.flips == 0 and #b2.logs == 0, 'Battle 2 is pure unmodified player run')
end

local function test_refusals_and_ineligible()
    -- 3. Refusal stop logs: unarmed Begin, missing CP, seat mismatch, non-1800 timer
    local unarmed = run_case({ previous = 0, armed = false })
    check(
        #unarmed.flips == 0
            and has_log(unarmed.logs, 'HG TEST stop reason=unarmed need=precache_armed got=false'),
        'unarmed Begin logs canonical stop reason'
    )
    local missing = run_case({ previous = 0, missing_a1 = true })
    check(
        #missing.flips == 0
            and has_log(missing.logs, 'HG TEST stop reason=missing_cp need=a1_and_g1 got=nil,g1'),
        'missing CP logs canonical stop reason'
    )
    local bad_seats = run_case({ previous = 0, allied_human = true, german_human = false })
    check(
        #bad_seats.flips == 0
            and has_log(bad_seats.logs, 'HG TEST stop reason=seats need=human_f2_ai_f1 got=mismatch'),
        'seat mismatch logs canonical stop reason'
    )
    local bad_timer = run_case({ previous = 0, timer = 900 })
    check(
        #bad_timer.flips == 0 and has_log(bad_timer.logs, 'HG TEST stop reason=timer need=1800 got=900'),
        'non-1800 timer logs canonical stop reason'
    )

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
