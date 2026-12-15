-- Private skirmish. Keep the game's own setup, control scoring and end paths.
require('MapScripts.FAR_20x22_MAP_03')

-- Only this map script needs the alias. Do not mutate the imported library.
InstanceInfo = setmetatable({
    GetBaseInstance = function() return 'FAR_20X22_MAP_04' end,
    GetTxtTagInstance = function() return 'TEXT_V2_BELLEAU' end
}, {__index = InstanceInfo})
MapData.ShowInstanceNameTimer = false

local duration = 60
local points, clock, row, team
local ended = false
local message = 'Bonus: take an enemy point and hold for 60s (not HQ)'

local function show(text)
    if message == text then return end
    message = text
    if row then Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false) end
end

local setup = SetObjectiveText
function SetObjectiveText()
    setup()
    row = Phase01_ObjectiveObjects.Bonus_01.Obj
    Misc.ListBoxText_Set_Text('designerTextListBox', row, message, false)
    Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
    Misc.TextControl_Set_Hidden('gameTimerGroup', true)
end

local function finish(text)
    if ended then return end
    ended = true
    if clock then Stop_Timer(clock) end
    for _, point in ipairs(points or {}) do
        if point.timer then Stop_Timer(point.timer); point.timer = nil end
    end
    show(text)
    print('V2 Belleau: ' .. text)
end

-- One-shot game timers measure possession, independent of the HUD refresh
-- and the main skirmish clock (which can pause while a point is contested).
local function startHold(point)
    local timer = Create_Timer()
    point.timer = timer
    Start_Timer(timer, false, duration, function()
        if ended or point.timer ~= timer then return end
        point.timer = nil
        if Get_Capture_Point_Owning_Team(point.ref) == team then
            finish('Bonus complete: foothold held for 60s')
        end
    end)
end

local function refresh(event)
    if not points or ended then return end
    local best = -1
    for _, point in ipairs(points) do
        local owner = Get_Capture_Point_Owning_Team(point.ref)
        if event and event.Object == point.ref and event.OwningTeamID ~= nil then
            owner = event.OwningTeamID
        end
        if owner ~= team then
            if point.timer then Stop_Timer(point.timer); point.timer = nil end
        else
            if not point.timer then startHold(point) end
            local remaining = Get_Timer_Remaining_Time(point.timer)
            if remaining then best = math.max(best, math.min(59, duration - math.ceil(remaining))) end
        end
    end
    if best >= 0 then
        show('Bonus: hold your foothold  ' .. best .. '/60s (longest)')
    else
        show('Bonus: take an enemy point and hold for 60s (not HQ)')
    end
end

local function begin()
    if points or ended then return end
    points = {}
    team = MapData.SideAInfo.TeamRef
    local enemy = MapData.SideBInfo.TeamRef
    if team ~= nil and enemy ~= nil and team ~= enemy then
        for _, side in ipairs({Faction1Control, Faction2Control}) do
            for _, slot in pairs(side.ControlPointsIds) do
                local ref = slot.obj_ref
                if ref and Get_Capture_Point_Owning_Team(ref) == enemy then
                    table.insert(points, {ref = ref})
                end
            end
        end
    end
    print('V2 Belleau: eligible points ' .. #points)
    if #points == 0 then return finish('Bonus unavailable: no opposing points') end
    clock = Create_Timer()
    Start_Timer(clock, true, 1, function() refresh() end)
end

local phase, capture = GamePhaseStarted_Handler, VictoryCPCheck
function GamePhaseStarted_Handler(data)
    phase(data)
    if data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then begin() end
end
function VictoryCPCheck(data)
    if data.CaptureEventType == 'Captured' then refresh(data) end
    return capture(data)
end

local expire, resolve = MainObjectiveTimerComplete, ServerTacticalStrategicScriptEvent_Handler
local endings = {
    HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue = true,
    HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue = true,
    SKIRMISH_MISSION_RESOLVE_Continue = true
}
function MainObjectiveTimerComplete(...)
    finish('Bonus incomplete: time ended')
    return expire(...)
end
function ServerTacticalStrategicScriptEvent_Handler(data)
    if endings[data.ScriptString] then finish('Bonus incomplete: battle ended') end
    return resolve(data)
end
print('V2 Belleau: objective loaded')
