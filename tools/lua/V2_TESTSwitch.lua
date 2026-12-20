-- Probe 1: only the 1916 entry can ask for a redirect. Never call from the destination.
local start, setup = Main, SetObjectiveText
local status = 'not attempted'
local entered = false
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

local function request()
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

function Main()
    if entered then
        return
    end
    entered = true
    local ok, value = pcall(request)
    status = ok and value or 'read error'
    log(status)
    if status ~= 'accepted' then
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
