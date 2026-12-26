-- Offline verification of tools/lua/V2_TESTHeldGround.lua (Battle 1 setup vs Battle 2 pass-through).
local script_path = (arg and arg[1]) or 'tools/lua/V2_TESTHeldGround.lua'

local function check(ok, msg)
    if not ok then
        error('FAIL: ' .. tostring(msg), 2)
    end
end

local function run_case(opts)
    local logs, flips, phases = {}, {}, {}
    local p_allied = { name = 'allied', human = opts.allied_human == true }
    local p_german = { name = 'german', human = opts.german_human ~= false }
    local cp_a1 = { name = 'CAPTURE_POINT_ALLIED_01_000' }
    local cp_g1 = { name = 'CAPTURE_POINT_GERMAN_01_000' }
    local armed_flag = false
    local env = {
        type = type,
        pcall = pcall,
        tostring = tostring,
        PG = { IsLoad = opts.is_load == true },
        MapData = {
            CurrentModeStringCheck = opts.mode or 'CAMPAIGN',
            SideAInfo = { FactionRef = 'Faction1', PlayerRef = p_allied },
            SideBInfo = { FactionRef = 'Faction2', PlayerRef = p_german },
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

-- 1. Battle 1 (previous == 0) on Verdun D1: shortens timer to 45 and flips A1->F2 + G1->F1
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

-- 2. Battle 2 (previous == 1): zero TEST actions, timer untouched, zero flips
local b2 = run_case({ previous = 1 })
check(b2.timer == 1800 and #b2.flips == 0 and #b2.logs == 0, 'Battle 2 is pure unmodified player run')

-- 3. Reload, wrong map, wrong region, non-1800 timer, or unarmed entry: zero TEST actions
for _, bad in ipairs({
    { is_load = true },
    { instance = 'V2_VERDUN_D2_BEAUMONT_1916' },
    { region = 32 },
    { timer = 900 },
    { armed = false },
}) do
    local res = run_case(bad)
    check(#res.flips == 0, 'ineligible case flips nothing')
end

print('test_held_ground_kit: PASS')
