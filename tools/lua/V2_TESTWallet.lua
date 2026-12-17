-- Private Belleau V2_TEST only. Read each field independently; never round a reading.
local function digits(limit, getter, ...)
    local ok, n = pcall(getter, ...)
    if not ok or type(n) ~= 'number' or not (n >= 0 and n <= limit) or n ~= math.floor(n) then
        return '?'
    end
    return n == 0 and '0' or tostring(n)
end

local function reserve(player, key)
    return PGGame.Get_Object_Attribute_Value(player, key)
end
local function population(player)
    return PGGame.Get_Player_Population(player)
end

local function army(player, regular, elite)
    local funds = digits(999999, Get_Player_Currency, player)
    local companies = digits(999, reserve, player, regular)
    if elite then
        companies = companies .. '/' .. digits(999, reserve, player, elite)
    end
    return funds .. '/' .. companies .. '/' .. digits(99, population, player)
end

local function routed(h, ai)
    if h.FactionRef ~= 'Faction1' or ai.FactionRef ~= 'Faction2' then
        return false
    end
    if not ((h.TeamRef == 0 and ai.TeamRef == 1) or (h.TeamRef == 1 and ai.TeamRef == 0)) then
        return false
    end
    return h.PlayerRef
        and ai.PlayerRef
        and h.PlayerRef ~= ai.PlayerRef
        and Is_Player_Human(h.PlayerRef) == true
        and Is_Player_Human(ai.PlayerRef) == false
end

local function sample(tag)
    local h, ai = MapData.SideAInfo, MapData.SideBInfo
    if Get_Instance_Name() == 'V2_WAIST_00' and routed(h, ai) then
        return tag
            .. ' H'
            .. army(h.PlayerRef, 'InfantryCompanyBritishCount')
            .. ' G'
            .. army(ai.PlayerRef, 'InfantryCompanyGermanCount', 'EliteCompanyGermanCount')
    end
end

local setup, phase = SetObjectiveText, GamePhaseStarted_Handler
if type(setup) ~= 'function' or type(phase) ~= 'function' then
    return true
end

-- Start sets the mode *after* fill. Never retry a missed first read or call it pre-purchase.
local early, attempted, sampled, live = nil, false, false, false
local function beforeFill()
    if not early then
        early = 'F ?'
        if MapData.CurrentModeStringCheck == nil and Get_Is_Campaign() == false then
            early = sample('F') or early
        end
    end
end
local fill = FillTrenchDataByInstance
if type(fill) == 'function' then
    function FillTrenchDataByInstance(...)
        pcall(beforeFill)
        return fill(...)
    end
end

local function show(tag)
    local row = Phase01_ObjectiveObjects.Bonus_01.Obj
    if MapData.CurrentModeStringCheck ~= 'SKIRMISH' or row ~= 'designerTextListBoxrow1' then
        return
    end
    local line = sample(tag)
    if line then
        Misc.ListBoxText_Set_Text('designerTextListBox', row, line, false)
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        return true
    end
end
local function showEarly(text)
    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
    if row == 'designerTextListBoxrow2' then
        Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
    end
end
local function afterSetup(...)
    if not attempted and not live then
        attempted = true
        early = early or 'F ?'
        local ok, wrote = pcall(show, 'S')
        sampled = ok and wrote == true
        if sampled then
            pcall(showEarly, early)
        end
    end
    return ...
end
local function onPhase(data)
    if type(data) ~= 'table' or live then
        return
    end
    if data.PhaseName == 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
        early = early or 'F ?'
    elseif data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
        early = early or 'F ?'
        live = true
        if sampled then
            show('L')
        end
    end
end
local function afterPhase(data, ...)
    pcall(onPhase, data)
    return ...
end
function SetObjectiveText(...)
    return afterSetup(setup(...))
end
function GamePhaseStarted_Handler(...)
    local data = ...
    return afterPhase(data, phase(...))
end
return true
