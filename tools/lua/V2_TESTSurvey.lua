-- Private TEST only. Install after the field and ground adapters, before the finish hook.
local phase, setup, tick = GamePhaseStarted_Handler, SetObjectiveText, CTrenchPauseTimer
if type(phase) ~= 'function' or type(setup) ~= 'function' then
    return function() end
end

local imported, read = pcall(require, 'MapScripts.V2_TESTWork')
local x, y, dig = 2420, -1180, false
local function sample()
    if imported and type(read) == 'function' then
        local ok, text = pcall(read, x, y, dig)
        if ok and type(text) == 'string' and #text > 0 and #text <= 36 and text:match('^[ -~]+$') then
            return text
        end
    end
    return '?'
end

-- Before ground selection, MapData does not yet advertise campaign mode.
-- Consume the first opportunity even on error: a retry could be looking at a rebuild.
local earliest, sites, pages, state
local elapsed, observeAt = 0, 0
local fill = FillTrenchDataByInstance
if type(fill) == 'function' then
    function FillTrenchDataByInstance(...)
        if not earliest and not sites then
            earliest = '?'
            local ok, campaign = pcall(Get_Is_Campaign)
            if ok and campaign == true then
                earliest = sample()
            end
        end
        return fill(...)
    end
end

local stage, ready, half, serial = nil, false, false, 0
local bounds
local function banner()
    local row = Phase01_ObjectiveObjects.MainObjective.Obj
    if row == 'designerTextListBoxrow3' then
        local text = 'E ' .. earliest
        if serial % 4 == 2 then
            local ok, value = pcall(bounds)
            text = 'Map ?'
            if
                ok
                and type(value) == 'string'
                and value:match('^X%-?%d+:%-?%d+ Y%-?%d+:%-?%d+$')
                and #value <= 30
            then
                text = value
            end
        end
        Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
    end
end

-- Keep the deployment witnesses for four stock ticks after the snapshot. The pages
-- replay one snapshot, never silently replacing a missing or damaged reading.
local function displaySites()
    if stage ~= 'D' then
        return
    end
    if not pages then
        if elapsed ~= observeAt then
            return
        end
        pages = { 'Sites ?', 'Map ?' }
        local readings = sites(read, bounds)
        local ok, first = pcall(state)
        readings[#readings + 1] = 'Sites / setup'
        readings[#readings + 1] = ok and type(first) == 'string' and first or 'V2_TEST ?'
        pages = readings
        return
    end
    serial = serial + 1
    if serial % 2 ~= 0 then
        return
    end
    local first = (serial - 2) % #pages + 1
    local list = 'designerTextListBox'
    if
        Phase01_ObjectiveObjects.Bonus_02.Obj == list .. 'row2'
        and Phase01_ObjectiveObjects.MainObjective.Obj == list .. 'row3'
    then
        Misc.ListBoxText_Set_Text(list, list .. 'row2', pages[first], false)
        Misc.ListBoxText_Set_Text(list, list .. 'row3', pages[first + 1], false)
    end
end

local function refresh()
    if not ready or not stage or MapData.CurrentModeStringCheck ~= 'CAMPAIGN' then
        return
    end
    if sites then
        return displaySites()
    end
    if stage == 'D' and serial % 2 == 0 then
        pcall(banner)
    end
    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
    if row == 'designerTextListBoxrow2' then
        local text = stage .. serial .. ' ' .. sample()
        serial = (serial + 1) % 100
        Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
    end
end

local function onPhase(data)
    local name = type(data) == 'table' and data.PhaseName
    if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not stage then
        earliest = earliest or '?'
        stage = 'D'
    elseif name == 'GAME_PHASE_TACTICAL_BATTLE' and stage == 'D' then
        -- Stock has reclaimed MainObjective for the live clock. Never borrow it again.
        stage, half, serial = 'L', false, 0
        refresh()
    end
end

local function onSetup()
    if stage and not ready and MapData.CurrentModeStringCheck == 'CAMPAIGN' then
        ready = true
        refresh()
    end
end

local function onTick()
    -- No new timer. Count completed stock calls, not wall time.
    if ready then
        -- Advance even on a missing campaign marker. Never read on a later tick.
        if sites and not pages then
            elapsed = elapsed + 1
        end
        half = not half
        if sites and not pages and elapsed == observeAt then
            half = false -- Align the page cadence to the observation, even on an odd tick.
        end
        if not half then
            refresh()
        end
    end
end

local function after(observe, data, ...)
    pcall(observe, data)
    return ...
end

function GamePhaseStarted_Handler(...)
    local data = ...
    return after(onPhase, data, phase(...))
end
function SetObjectiveText(...)
    return after(onSetup, nil, setup(...))
end
if type(tick) == 'function' then
    function CTrenchPauseTimer(...)
        return after(onTick, nil, tick(...))
    end
end
return function(reader, low, high, site_reader, saved, delay)
    -- The Joints observation waits for ten completed stock ticks. Sites still reads at setup.
    observeAt = delay or 0
    bounds, sites, state = reader, site_reader, saved
    if low ~= nil or high ~= nil then
        x, y, dig = low, high, true
    end
end
