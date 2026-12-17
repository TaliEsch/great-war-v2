-- Private fresh-match observation only. Append to the single-field control.
-- Never registered separately. The original callbacks still own every action.
do
    local closed, ready = false, false
    local seen = {}
    local function emit(text)
        pcall(print, '[V2CHK] ' .. text)
    end
    local function number(read, ...)
        local ok, value = pcall(read, ...)
        if ok and type(value) == 'number' then
            return tostring(value)
        end
        return '?'
    end
    local function supply(side)
        if side and side.PlayerRef then
            return number(Get_Player_Currency, side.PlayerRef)
        end
        return '?'
    end
    local function position(name, point)
        local obj = Get_Object_By_Name(name)
        if not obj or not Is_Object_Valid(obj) or Get_Object_Name(obj) ~= name then
            return
        end
        local x, y = number(Get_Object_X, obj), number(Get_Object_Y, obj)
        local bits = '?'
        if tonumber(x) and tonumber(y) then
            bits = number(Get_Terrain_Region_Bits_At_Location, tonumber(x), tonumber(y))
        end
        local team = point and ' team=' .. number(Get_Capture_Point_Owning_Team, obj) or ''
        return ' x=' .. x .. ' y=' .. y .. ' bits=' .. bits .. team
    end
    local function inspect(name, point)
        local ok, info = pcall(position, name, point)
        emit(name .. (ok and info or ' ?'))
    end
    local function report_positions()
        local side = MapData.SideAInfo
        local faction = side and side.FactionRef
        emit('human=' .. (faction == 'Faction1' and 'allied' or faction == 'Faction2' and 'german' or '?'))
        for _, name in ipairs({
            'PLAYER_COMMAND_TRENCH',
            'GERMAN_COMMAND_TRNCH',
            'CAPTURE_POINT_ALLIED_01_000',
            'CAPTURE_POINT_GERMAN_01_000',
            'CAPTURE_POINT_GERMAN_02_000',
        }) do
            inspect(name, true)
        end
        for n = 0, 9 do
            inspect('REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_00' .. n, false)
        end
    end
    local function report(stage)
        if closed or PG.IsLoad or seen[stage] then
            return
        end
        if stage == 'accept' or stage == 'decline' then
            if seen.choice then
                return
            end
            seen.choice = true
        end
        seen[stage] = true
        if stage == 'start' then
            ready = true
        end
        if stage == 'battle' then
            closed = true
        end
        local status = ready and ' ready' or ' early'
        emit(stage .. status .. ' human=' .. supply(MapData.SideAInfo) .. ' ai=' .. supply(MapData.SideBInfo))
        if stage ~= 'start' then
            return
        end
        report_positions()
    end
    -- Varargs retain nils and all return values. Do not catch a stock error.
    local function after(stage, ...)
        if stage then
            pcall(report, stage)
        end
        return ...
    end
    local main, start, phase = Main_NoLoad, Start, GamePhaseStarted_Handler
    local offer, reply = DelayedAskAboutPlayerSkirmishTemplate, ServerTacticalStrategicScriptEvent_Handler
    function Main_NoLoad(...)
        pcall(report, 'entry')
        return main(...)
    end
    function Start(...)
        return after('start', start(...))
    end
    function GamePhaseStarted_Handler(data, ...)
        if data.PhaseName == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
            pcall(report, 'deployment')
        end
        if data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
            pcall(report, 'battle')
        end
        return phase(data, ...)
    end
    function DelayedAskAboutPlayerSkirmishTemplate(...)
        return after('offer', offer(...))
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        local key = data.ScriptString
        local stage = key == 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_01_Continue' and 'accept'
            or key == 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue' and 'decline'
        return after(stage, reply(data, ...))
    end
end
