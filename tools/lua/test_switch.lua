-- Never emulate a real transition. Prove only which call would be made and what remains on refusal.
local fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = fixture(source)
local name = 'FAR_20x25_MAP_02_000_ALLIED_'
local guards = {
    load = 'not fresh campaign',
    custom = 'not fresh campaign',
    id = 'wrong source',
    missing = 'API absent',
    native = 'call error',
    edge = 'not Thionville',
    error = 'read error',
}
local function public_hud(env)
    local writes, bonus = {}, {}
    env.Phase01_ObjectiveObjects = { Bonus_02 = bonus }
    env.Misc = {
        ListBoxText_Set_Text = function(...)
            writes[#writes + 1] = { ... }
        end,
    }
    env.SetObjectiveText = function(...)
        return ...
    end
    load('tools/lua/V2_TESTSwitch.lua', env)
    return function()
        bonus.Obj = 'designerTextListBoxrow3'
        env.SetObjectiveText()
        confirm(#writes == 0)
        bonus.Obj = 'designerTextListBoxrow2'
        local a, b, c = env.SetObjectiveText(41, nil, 43)
        confirm(a == 41 and b == nil and c == 43 and #writes == 1)
        local line = writes[1]
        confirm(line[1] == 'designerTextListBox' and line[2] == bonus.Obj and line[4] == false)
        return line[3]
    end
end
local function observe(env, verify, side, status, accepted)
    if source then
        if accepted then
            return
        end
        -- Remove adverse reads after Main so the stock HUD can open normally.
        env.PG.IsLoad = false
        env.Get_Is_Campaign = function()
            return true
        end
        env.PGServer.Get_Current_Defender_Strategic_Region = function()
            return 32
        end
    end
    local row = verify()
    if side == 'B' then
        confirm(not row:match('^Switch:'))
    else
        confirm(row == 'Switch: ' .. status)
    end
end
local function opening(env, side, fault)
    local verify
    local starts = 0
    local function start()
        starts = starts + 1
        return 7, nil, 3
    end
    if source then
        verify = field(dir, env, side, function() end, nil, nil, nil, true)
        env.Timer = {
            Create = function()
                return { Start = function() end }
            end,
        }
        env.Register_Global_Signal = function() end
        env.Set_Forwards_Barks = start
    else
        env.PGServer = {}
        env.Main = start
        verify = public_hud(env)
    end
    env.PG = { IsLoad = fault == 'load' }
    env.Get_Is_Campaign = function()
        return fault ~= 'custom'
    end
    if not source or fault == 'id' then
        env.Get_Instance_Name = function()
            return name .. (fault == 'id' and '1918' or '1916')
        end
    end
    env.PGServer.Get_Current_Defender_Strategic_Region = function()
        if fault == 'error' then
            error('read')
        end
        return fault == 'edge' and 19 or 32
    end
    return verify, function()
        return starts
    end
end
local function install(env, result, fault)
    local calls, arguments, logs = 0, nil, {}
    env.PGServer.Console_Log = function(message)
        logs[#logs + 1] = message
    end
    if fault ~= 'missing' then
        env.PGServer.Switch_Instance = function(...)
            calls = calls + 1
            arguments = { ... }
            if fault == 'native' then
                error('native')
            end
            return result
        end
    end
    return function()
        return calls, arguments, logs
    end
end
local function validate_call(receipt, side, fault, result)
    local calls, arguments, logs = receipt()
    local prefix = 'V2 switch explicit: '
    local status = guards[fault]
        or (result == true and 'accepted' or result == false and 'refused' or 'no boolean')
    if side == 'B' then
        confirm(#logs == 0)
    else
        confirm(#logs == 1 + calls and logs[#logs] == prefix .. status)
        if calls == 1 then
            confirm(logs[1] == prefix .. 'request 1918')
        end
    end
    if side == 'B' or (fault and fault ~= 'native') then
        confirm(calls == 0)
    else
        confirm(
            calls == 1
                and table.concat(arguments, ' ')
                    == string.upper(name) .. '1918 Faction1 Faction1 Faction2 Faction2'
        )
    end
    return status
end
local function trial(result, fault, side)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local verify, starts = opening(env, side, fault)
    local receipt = install(env, result, fault)
    local a, b, c = env.Main()
    if side == 'A' then
        env.Main()
    end
    local status = validate_call(receipt, side, fault, result)
    local accepted = side == 'A' and result == true and not fault
    confirm(starts() == (accepted and 0 or 1))
    if not source and not accepted then
        confirm(a == 7 and b == nil and c == 3)
    end
    observe(env, verify, side, status, accepted)
end
trial(true, nil, 'A')
trial(false, nil, 'A')
trial(nil, nil, 'A')
for _, fault in ipairs({ 'load', 'id', 'edge', 'error', 'custom', 'native', 'missing' }) do
    trial(true, fault, 'A')
end
if source then
    trial(true, nil, 'B')
end
print('Deep Front switch: explicit arguments, guards, refusal, destination (offline)')
