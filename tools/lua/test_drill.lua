-- Private seals also import both adapters through the real terrain entry and sandbox.
local host, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = host(source)
local function exercise()
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local function echo(...)
        return ...
    end
    if dir then
        local verify = field(dir, env, 'A', echo, nil, nil, nil, 'drill')
        verify()
    else
        env.PGGame, env.Misc, env.MapData = {}, {}, {}
        env.PGServer = {
            Get_Current_Defender_Strategic_Region = function()
                return 32
            end,
            Get_Current_Front_Battle_Count = function()
                return 0
            end,
            Get_Current_Front_Age = function()
                return 17
            end,
        }
        env.Get_Instance_Name = function()
            return 'FAR_20X25_MAP_02_000_ALLIED_1916'
        end
        env.require = function(key)
            if key == 'MapScripts.V2_TESTSettlement' then
                return load('tools/lua/V2_TESTSettlement.lua', env)
            end
            confirm(key:match('^V2%.[%a%.]+$'))
            return load('mod/Data/luaversions/current/lua/' .. key:gsub('%.', '/') .. '.lua', env)
        end
        env.ServerTacticalStrategicScriptEvent_Handler, env.GamePhaseStarted_Handler = echo, echo
        env.CTrenchPauseTimer = echo
        load('tools/lua/V2_TESTDrill.lua', env)(load('tools/lua/V2_TESTParapet.lua', env))
    end
    return env
end

local function run(fault)
    local env = exercise()
    env.PG = { IsLoad = fault == 'reload' }
    env.Get_Is_Campaign = function()
        return true
    end
    env.Get_Is_Human_Attacker = env.Get_Is_Campaign
    env.Is_Player_Human = function(ref)
        return ref == 1
    end
    env.MapData =
        { SideAInfo = { PlayerRef = 1 }, SideBInfo = { PlayerRef = 2 }, CurrentModeStringCheck = 'CAMPAIGN' }
    env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
    env.PGGame.Get_Player_Supply = function(ref)
        return ref == 1 and 1253 or 1195
    end
    env.PGGame.Get_Player_Currency = function(ref)
        return fault == 'currency' and ref == 1 and 375 or env.PGGame.Get_Player_Supply(ref)
    end
    local prompts, last = 0, nil
    env.Misc.StartTacticalStrategicGameEvent = function(card)
        confirm(card == 'V2_TURN_AT_X')
        prompts = prompts + 1
    end
    env.Misc.ListBoxText_Set_Text = function(group, row, text, use)
        confirm(group == 'designerTextListBox' and row == group .. 'row2' and use == false)
        last = text
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    for _ = 1, 4 do
        env.CTrenchPauseTimer()
    end
    confirm(prompts == 0)
    env.CTrenchPauseTimer()
    env.CTrenchPauseTimer()
    if fault == 'currency' or fault == 'reload' then
        confirm(prompts == 0 and last == 'Drill offer refused', fault)
        return
    end
    confirm(prompts == 1 and last == 'Drill quoted')
    local function answer(button)
        env.ServerTacticalStrategicScriptEvent_Handler({
            StrategicEvent = 'V2_TURN_AT_X',
            ScriptString = button,
        })
    end
    local action = fault == 'keep' and 'V2_X_KEEP' or 'V2_X_TURN'
    answer(action)
    confirm(last == (fault == 'keep' and 'Drill keep' or 'Drill turn'))
    answer(action .. '_CONFIRM')
    confirm(last == (fault == 'keep' and 'Drill kept' or 'Drill TURN + OK / 1253 / paid 0'))
end
for _, fault in ipairs({ 'currency', 'reload', 'keep', 'turn' }) do
    run(fault)
end
