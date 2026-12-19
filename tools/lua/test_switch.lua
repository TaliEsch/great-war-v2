-- Never emulate a real transition. Prove only which call would be made and what remains on refusal.
local fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = fixture(source)
local name = 'FAR_20x25_MAP_02_000_ALLIED_'
local function observe(verify, side, fault, result)
    if not fault or fault == 'missing' or fault == 'native' then
        local row = verify()
        if side == 'B' then
            confirm(not row:match('^Switch:'))
        elseif fault == 'native' then
            confirm(row == 'Switch: call error')
        elseif fault == 'missing' then
            confirm(row == 'Switch: API absent')
        else
            confirm(row == (result == false and 'Switch: refused' or 'Switch: no boolean'))
        end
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
        env.Main, env.SetObjectiveText = start, function() end
        load('tools/lua/V2_TESTSwitch.lua', env)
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
    local calls, arguments = 0, nil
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
        return calls, arguments
    end
end
local function validate_call(receipt, side, fault)
    local calls, arguments = receipt()
    if side == 'B' or (fault and fault ~= 'native') then
        confirm(calls == 0)
    else
        confirm(
            calls == 1
                and table.concat(arguments, ' ')
                    == string.upper(name) .. '1918 Faction1 Faction1 Faction2 Faction2'
        )
    end
end
local function trial(result, fault, side)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local verify, starts = opening(env, side, fault)
    local receipt = install(env, result, fault)
    local a, b, c = env.Main()
    if side == 'A' then
        env.Main()
    end
    validate_call(receipt, side, fault)
    local accepted = side == 'A' and result == true and not fault
    confirm(starts() == (accepted and 0 or 1))
    if not source and not accepted then
        confirm(a == 7 and b == nil and c == 3)
    end
    if source and not accepted then
        observe(verify, side, fault, result)
    end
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
