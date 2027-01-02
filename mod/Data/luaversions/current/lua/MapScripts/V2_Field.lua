-- Loaded only by one V2 skirmish entry in this map VM. Keep the shipped setup,
-- clock, score and end paths. There is no second game result or reward.
require('MapScripts.FAR_20x22_MAP_03')

local endings = {
    HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue = true,
    HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue = true,
    SKIRMISH_MISSION_RESOLVE_Continue = true,
}

return function(spec)
    -- Let the normal script do dated damage and template selection. Do not
    -- change the shared InstanceInfo library (other maps must not see this).
    InstanceInfo = {
        GetBaseInstance = function()
            return spec.base
        end,
        GetTxtTagInstance = function()
            return spec.tag
        end,
    }
    MapData.ShowInstanceNameTimer = false
    local message, row = spec.intro, nil
    local field = { home = {}, away = {} }
    local timers, started, ended = {}, false, false
    local function log(text)
        print(spec.tag .. ': ' .. text)
    end
    function field.show(text)
        if message == text then
            return
        end
        message = text
        if row then
            Misc.ListBoxText_Set_Text('designerTextListBox', row, text, false)
        end
    end
    -- The normal skirmish hides these rows and sometimes passes already
    -- formatted text as a translation ID. Only adapt this map's bindings.
    local stock = Misc
    Misc = {}
    for key, fn in pairs(stock) do
        Misc[key] = fn
    end
    local function formatted(group, text, useID)
        return group == 'designerTextListBox'
            and useID == true
            and type(text) == 'string'
            and not string.match(text, '^TEXT_[%w_]+$')
    end
    function Misc.ListBoxText_Add_Text(group, text, useID)
        if not row and formatted(group, text, useID) then
            useID = false
        end
        return stock.ListBoxText_Add_Text(group, text, useID)
    end
    function Misc.ListBoxText_Set_Text(group, id, text, useID)
        local objectives = Phase01_ObjectiveObjects
        if
            (id == objectives.Bonus_02.Obj or id == objectives.MainObjective.Obj)
            and formatted(group, text, useID)
        then
            useID = false
        end
        return stock.ListBoxText_Set_Text(group, id, text, useID)
    end
    local setup = SetObjectiveText
    function SetObjectiveText()
        setup()
        row = Phase01_ObjectiveObjects.Bonus_01.Obj
        Misc.ListBoxText_Set_Text('designerTextListBox', row, message, false)
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
        Misc.TextControl_Set_Hidden('gameTimerGroup', true)
    end

    -- Registered at script load so SaveLoad can serialize recurring timers.
    function V2_FieldTick(_, timer)
        local entry = timer ~= nil and timers[timer] or nil
        if ended or not entry then
            if timer ~= nil and type(Stop_Timer) == 'function' then
                pcall(Stop_Timer, timer)
            end
            return
        end
        if not entry.repeating then
            timers[timer] = nil
        end
        entry.callback()
    end
    function field.cancel(timer)
        if timers[timer] then
            timers[timer] = nil
            Stop_Timer(timer)
        end
    end
    local function schedule(seconds, repeating, callback)
        local timer = Create_Timer()
        timers[timer] = { repeating = repeating, callback = callback }
        Start_Timer(timer, repeating, seconds, V2_FieldTick)
        return timer
    end
    function field.after(seconds, callback)
        return schedule(seconds, false, callback)
    end
    function field.finish(text)
        if ended then
            return
        end
        ended = true
        for timer in pairs(timers) do
            field.cancel(timer)
        end
        field.show(text)
        log(text)
    end
    function field.owns(point, event)
        if event and event.Object == point and event.OwningTeamID ~= nil then
            return event.OwningTeamID == field.team
        end
        return Get_Capture_Point_Owning_Team(point) == field.team
    end
    local function begin()
        if started or ended then
            return
        end
        started = true
        field.team = MapData.SideAInfo.TeamRef
        local other = MapData.SideBInfo.TeamRef
        if field.team == nil or other == nil or field.team == other then
            return field.finish('Bonus unavailable: unknown teams')
        end
        local seen = {}
        for _, faction in ipairs({ Faction1Control, Faction2Control }) do
            for _, slot in pairs(faction.ControlPointsIds) do
                local ref = slot.obj_ref
                if ref and not seen[ref] then
                    seen[ref] = true
                    local owner = Get_Capture_Point_Owning_Team(ref)
                    if owner == field.team then
                        table.insert(field.home, ref)
                    elseif owner == other then
                        table.insert(field.away, ref)
                    end
                end
            end
        end
        log('home=' .. #field.home .. ' opposing=' .. #field.away)
        spec.begin(field)
        if not ended then
            field.update()
            if not ended then
                schedule(1, true, function()
                    field.update()
                end)
            end
        end
    end
    local phase, capture = GamePhaseStarted_Handler, VictoryCPCheck
    function GamePhaseStarted_Handler(data)
        phase(data)
        if data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
            begin()
        end
    end
    function VictoryCPCheck(data)
        if started and not ended and data.CaptureEventType == 'Captured' then
            field.update(data)
        end
        return capture(data)
    end
    local expire, resolve = MainObjectiveTimerComplete, ServerTacticalStrategicScriptEvent_Handler
    function MainObjectiveTimerComplete(...)
        field.finish(spec.early or 'Bonus incomplete: time ended')
        return expire(...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data)
        if endings[data.ScriptString] then
            field.finish(spec.early or 'Bonus incomplete: battle ended')
        end
        return resolve(data)
    end
    log('objective loaded')
end
