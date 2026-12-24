-- The timer, tie check and stock acceptance sender are real. No score editing by the kit.
local function team(n)
    return {
        PlayerRef = {},
        TeamRef = n - 1,
        FactionRef = 'Faction' .. n,
        CPoints = {
            CPointsOwned = 3,
            CPointsMax = 6,
        },
    }
end
local function build(load, factory, confirm, mode)
    local e = factory()
    local a, b = team(1), team(2)
    local h = { events = 0, ticks = 0, ok = mode ~= 'unarmed', count = 0, lines = {} }
    local player = a.PlayerRef
    e.MapData = {
        SideAInfo = a,
        SideBInfo = b,
        CurrentModeStringCheck = 'CAMPAIGN',
        Override_Victory = true,
        Override_Victory_Value = 3,
    }
    e.PG = { IsLoad = mode == 'reload' }
    e.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    e.Get_Is_Campaign = function()
        return true
    end
    e.Get_Is_Human_Attacker = e.Get_Is_Campaign
    e.Get_Instance_Name = function()
        return 'FAR_20X25_MAP_02_000_ALLIED_1916'
    end
    e.Is_Player_Human = function(p)
        return p == player
    end
    e.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Get_Current_Front_Age = function()
            return 17
        end,
        Get_Current_Front_Battle_Count = function()
            return h.count
        end,
    }
    e.V2Engine = {
        Log = function(level, line)
            confirm(level == 'INFO')
            h.lines[#h.lines + 1] = line
            return mode ~= 'muted'
        end,
    }
    e.require = function(name)
        if name == 'MapScripts.V2_MarchOrders' then
            e.GamePhaseStarted_Handler = function(_)
                return 'stock'
            end
            e.CTrenchPauseTimer = function()
                h.ticks = h.ticks + 1
                return h.ticks, nil, 11
            end
            e.ServerTacticalStrategicScriptEvent_Handler = function(data)
                h.events = h.events + 1
                h.when = h.ticks
                h.choice = data.ScriptString
                if mode == 'throws' then
                    error('handler refused')
                end
                if mode ~= 'deferred' then
                    a.CPoints.CPointsOwned, b.CPoints.CPointsOwned = 6, 0
                    e.MapData.Override_Victory_Value = 7
                end
            end
            return function()
                return h.ok
            end
        end
        return load('tools/lua/' .. assert(name:match('^MapScripts%.(V2_TEST%a+)$')) .. '.lua', e)
    end
    load('tools/lua/V2_TESTMarch.lua', e)
    return h, e
end
local function change(mode, h, e)
    if mode == 'lost' then
        e.MapData.SideBInfo.CPoints.CPointsOwned = 2
    elseif mode == 'moved' then
        e.MapData.SideBInfo.PlayerRef = {}
    elseif mode == 'late' then
        h.ok = false
    elseif mode == 'changed' then
        h.count = 1
    elseif mode == 'expired' then
        e.GamePhaseStarted_Handler({ PhaseName = 'END' })
    end
end
return function(load, factory, confirm)
    for _, mode in ipairs({
        'live',
        'deferred',
        'throws',
        'unarmed',
        'reload',
        'return',
        'lost',
        'moved',
        'late',
        'changed',
        'expired',
        'muted',
    }) do
        local h, e = build(load, factory, confirm, mode)
        if mode == 'return' then
            h.count = 2
        end
        local function phase(name)
            confirm(e.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name }) == 'stock')
        end
        phase('PRE_BATTLE')
        e.CTrenchPauseTimer()
        phase('PRE_BATTLE_EVENTS')
        phase('BATTLE')
        for _ = 1, 59 do
            e.CTrenchPauseTimer()
        end
        confirm(h.events == 0)
        change(mode, h, e)
        for _ = 1, 65 do
            local n, empty, t = e.CTrenchPauseTimer()
            confirm(n == h.ticks and empty == nil and t == 11)
        end
        if mode == 'live' or mode == 'throws' or mode == 'deferred' then
            confirm(
                h.events == 1 and h.when == 61 and h.choice == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue'
            )
            confirm(#h.lines == 2)
            if mode == 'throws' then
                confirm(h.lines[2] == 'March setup refused battle handler refused')
            else
                confirm(
                    h.lines[2] == 'March setup accept tick=60 points=3/3 sweep=' .. tostring(mode == 'live')
                )
            end
        else
            confirm(h.events == 0, mode)
            local begin = mode == 'unarmed' or mode == 'reload' or mode == 'return'
            if mode == 'expired' then
                confirm(#h.lines == 1 and h.lines[1] == 'March setup armed May points=3/3')
            else
                local phase = (begin or mode == 'muted') and 'begin' or 'battle'
                confirm(
                    #h.lines == (begin and 1 or 2)
                        and h.lines[#h.lines]:match('^March setup refused ' .. phase .. ' %a'),
                    mode
                )
            end
        end
    end
end
