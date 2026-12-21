-- V2_TEST: one deployment snapshot, not a strategic balance or forecast.
local function number(getter, low, high, ...)
    if type(getter) ~= 'function' then
        return '?'
    end
    local ok, value = pcall(getter, ...)
    if ok and type(value) == 'number' and value >= low and value <= high and value == math.floor(value) then
        return tostring(value)
    end
    return '?'
end

local function supply(side)
    if not PGGame or not side or not side.PlayerRef then
        return '?'
    end
    return number(PGGame.Get_Player_Supply, 0, 999999, side.PlayerRef)
end

local function snapshot()
    local turn = number(PGGame and PGGame.Get_Campaign_Game_Round, 0, 9999)
    local year = number(PGGame and PGGame.Get_Campaign_Date_Year, 1914, 9999)
    -- Keep the engine's raw month; do not assume its index convention.
    local month = number(PGGame and PGGame.Get_Campaign_Date_Month, 0, 12)
    return 'V2_TEST T'
        .. turn
        .. ' Y'
        .. year
        .. ' M'
        .. month
        .. ' local A/B '
        .. supply(MapData.SideAInfo)
        .. '/'
        .. supply(MapData.SideBInfo)
end

local inspect
local first = 'V2_TEST ?'
local stock = SetObjectiveText
if type(stock) == 'function' then
    local attempted = false
    local function show()
        if MapData.CurrentModeStringCheck ~= 'CAMPAIGN' then
            return
        end
        -- Row five is clipped. Borrow the stock timer handle until the live timer redraws it.
        local row = Phase01_ObjectiveObjects.MainObjective.Obj
        if not attempted and type(row) == 'string' and row:match('^designerTextListBoxrow%d+$') then
            attempted = true
            first = snapshot()
            Misc.ListBoxText_Set_Text('designerTextListBox', row, first, false)
        end
    end
    local function after(...)
        pcall(show)
        if inspect then
            local once = inspect
            inspect = nil
            pcall(once)
        end
        return ...
    end
    function SetObjectiveText(...)
        return after(stock(...))
    end
end
-- Sites may replay the original text, never another balance query.
return function(observe)
    if observe then
        assert(not inspect, 'already registered')
        inspect = observe
    end
    return first
end
