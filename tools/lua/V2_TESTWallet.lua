-- Private V2_TEST observations only. Do not infer spending or the order of AI callbacks.
local function currency(player)
    local ok, amount = pcall(Get_Player_Currency, player)
    -- The stock getter can return a number. Never coerce or round a missing or fractional reading.
    if
        ok
        and type(amount) == 'number'
        and amount >= 0
        and amount <= 999999
        and amount == math.floor(amount)
    then
        return tostring(amount)
    end
    return '?'
end

local function observe(tag)
    if MapData.CurrentModeStringCheck ~= 'SKIRMISH' or Get_Instance_Name() ~= 'V2_WAIST_00' then
        return
    end
    local h, ai = MapData.SideAInfo, MapData.SideBInfo
    if not ((h.TeamRef == 0 and ai.TeamRef == 1) or (h.TeamRef == 1 and ai.TeamRef == 0)) then
        return
    end
    if
        not h.PlayerRef
        or not ai.PlayerRef
        or h.PlayerRef == ai.PlayerRef
        or Is_Player_Human(h.PlayerRef) ~= true
        or Is_Player_Human(ai.PlayerRef) ~= false
    then
        return
    end
    local row = Phase01_ObjectiveObjects.Bonus_01.Obj
    if type(row) == 'string' and row:match('^designerTextListBoxrow%d+$') then
        local text = 'V2_TEST ' .. tag .. ' H/AI ' .. currency(h.PlayerRef) .. '/' .. currency(ai.PlayerRef)
        Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        return true
    end
end

local setup, phase = SetObjectiveText, GamePhaseStarted_Handler
if type(setup) == 'function' and type(phase) == 'function' then
    local attempted, sampled, live = false, false, false
    local function afterSetup(...)
        if not attempted and not live then
            attempted = true
            local ok, wrote = pcall(observe, 'Setup')
            sampled = ok and wrote == true
        end
        return ...
    end
    local function afterPhase(data, ...)
        if not live and type(data) == 'table' and data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
            live = true
            if sampled then
                pcall(observe, 'Live')
            end
        end
        return ...
    end
    function SetObjectiveText(...)
        return afterSetup(setup(...))
    end
    function GamePhaseStarted_Handler(data, ...)
        return afterPhase(data, phase(data, ...))
    end
end
return true
