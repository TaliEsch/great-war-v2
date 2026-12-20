-- Probe 1: only the 1916 entry can ask for a redirect. Never call from the destination.
local start, setup = Main, SetObjectiveText
local status = 'not attempted'
-- Stock subtitle with no audio or advisor controls (UICinematics.xml:2032).
local cue = 'HISTORICAL_SCND_YPRESS_PREBATTLE_BARK_00_B'
local entered, pending = false, nil
local mode = 'unconfigured'
local redirect

local function explicit()
    return PGServer.Switch_Instance(
        'FAR_20X25_MAP_02_000_ALLIED_1918',
        'Faction1',
        'Faction1',
        'Faction2',
        'Faction2'
    )
end

local function log(message)
    if PGServer then
        pcall(PGServer.Console_Log, 'V2 switch ' .. mode .. ': ' .. message)
    end
end

local function guard()
    if not PG or PG.IsLoad or Get_Is_Campaign() ~= true then
        return 'not fresh campaign'
    end
    if string.upper(Get_Instance_Name()) ~= 'FAR_20X25_MAP_02_000_ALLIED_1916' then
        return 'wrong source'
    end
    if PGServer.Get_Current_Defender_Strategic_Region() ~= 32 then
        return 'not Thionville'
    end
    if type(PGServer.Switch_Instance) ~= 'function' then
        return 'API absent'
    end
    if not redirect then
        return 'mode absent'
    end
    if not ClientGUIUtils or type(ClientGUIUtils.Client_Start_Bark) ~= 'function' then
        return 'cue absent'
    end
    if
        type(PGServer.Server_Register_Bark_Started_Event) ~= 'function'
        or type(PGServer.Server_Unregister_Cinematic_Event) ~= 'function'
    then
        return 'cue absent'
    end
end

local function request()
    local reason = guard()
    if reason then
        return reason
    end
    log('request 1918')
    local ok, result = pcall(redirect)
    if not ok then
        return 'call error'
    end
    if result == true then
        return 'accepted'
    end
    return result == false and 'refused' or 'no boolean'
end

local function disarm()
    local handle = pending
    pending = nil
    pcall(PGServer.Server_Unregister_Cinematic_Event, handle)
end

-- READY is too early: wait for the client to start this specific queued subtitle.
local function started(name, handle)
    if not pending or pending ~= handle or name ~= cue then
        return
    end
    disarm()
    local ok, value = pcall(request)
    status = ok and value or 'read error'
    log(status)
    if status ~= 'accepted' then
        start()
    end
end

local function arm()
    local reason = guard()
    if reason then
        return reason
    end
    local handle = PGServer.Server_Register_Bark_Started_Event(cue, started)
    if not handle then
        return 'registration failed'
    end
    -- Do not accept callbacks while the send is still on the stack or after a failed send.
    if not pcall(ClientGUIUtils.Client_Start_Bark, true, cue) then
        pcall(PGServer.Server_Unregister_Cinematic_Event, handle)
        return 'queue failed'
    end
    pending = handle
    return 'armed bark'
end

function Main()
    if entered then
        return
    end
    entered = true
    local ok, value = pcall(arm)
    status = ok and value or 'read error'
    log(status)
    -- Starting A's timer here could spend campaign supplies on the discarded field.
    if not pending then
        return start()
    end
end

-- The server console payload may be absent. A surviving source can show the exact failure.
local function show()
    if Phase01_ObjectiveObjects.Bonus_02.Obj == 'designerTextListBoxrow2' then
        Misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow2', 'Switch: ' .. status, false)
    end
end
local function after(...)
    pcall(show)
    return ...
end
function SetObjectiveText(...)
    return after(setup(...))
end

-- The sealed A entry chooses one call shape. A missing helper never falls back to explicit.
return function(method)
    if not entered and not redirect then
        if method == 'explicit' then
            mode, redirect = 'explicit', explicit
        elseif type(method) == 'function' then
            mode, redirect = 'omitted', method
        end
    end
end
