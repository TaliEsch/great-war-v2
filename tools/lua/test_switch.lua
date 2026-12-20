-- Never emulate a real transition. Prove only which call would be made and what remains on refusal.
local fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local mode = arg[3] or 'switch'
confirm(mode == 'switch' or mode == 'omit')
local load, sandbox, restricted, _, field = fixture(source)
local name = 'FAR_20x25_MAP_02_000_ALLIED_'
local guards = {
    no_unregister = 'cue absent',
    no_listener = 'cue absent',
    no_rpc = 'cue absent',
    no_handle = 'registration failed',
    no_send = 'queue failed',
    changed = 'not fresh campaign',
    load = 'not fresh campaign',
    custom = 'not fresh campaign',
    id = 'wrong source',
    missing = 'API absent',
    native = 'call error',
    edge = 'not Thionville',
    setup = 'mode absent',
    error = 'read error',
}
local function public_hud(env, fault)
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
    local choose = load('tools/lua/V2_TESTSwitch.lua', env)
    local omit = load('tools/lua/V2_TESTDefault.lua', env)
    if fault == 'setup' then
        choose(nil)
    elseif mode == 'omit' then
        choose(omit)
        choose('explicit')
    else
        choose('explicit')
        choose(omit)
    end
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
        verify = field(dir, env, side, function() end, nil, nil, nil, mode)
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
        verify = public_hud(env, fault)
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
            arguments = { n = select('#', ...), values = { ... } }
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
local function verify_arguments(calls, arguments, side, fault)
    if side == 'B' or (fault and fault ~= 'native') then
        confirm(calls == 0)
        return
    end
    confirm(calls == 1 and arguments.values[1] == string.upper(name) .. '1918')
    if mode == 'omit' then
        confirm(arguments.n == 1)
    else
        confirm(
            arguments.n == 5 and table.concat(arguments.values, ' ', 2) == 'Faction1 Faction1 Faction2 Faction2'
        )
    end
end
local function validate_call(receipt, side, fault, result, armed)
    local calls, arguments, logs = receipt()
    local prefix = 'V2 switch '
        .. (fault == 'setup' and 'unconfigured' or mode == 'omit' and 'omitted' or 'explicit')
        .. ': '
    local status = guards[fault]
        or (result == true and 'accepted' or result == false and 'refused' or 'no boolean')
    if side == 'B' then
        confirm(#logs == 0)
    else
        if armed then
            confirm(table.remove(logs, 1) == prefix .. 'armed bark')
        end
        confirm(#logs == 1 + calls and logs[#logs] == prefix .. status)
        if calls == 1 then
            confirm(logs[1] == prefix .. 'request 1918')
        end
    end
    verify_arguments(calls, arguments, side, fault)
    return status
end
local function client(env, fault)
    local cue = 'HISTORICAL_SCND_YPRESS_PREBATTLE_BARK_00_B'
    local handle, callback, sent, removed = {}, nil, 0, 0
    local function fire(id, token)
        return assert(callback, 'no registered listener')(id, token)
    end
    if fault ~= 'no_listener' then
        env.PGServer.Server_Register_Bark_Started_Event = function(id, listener)
            confirm(id == cue and callback == nil)
            callback = listener
            if fault ~= 'no_handle' then
                return handle
            end
        end
    end
    if fault ~= 'no_unregister' then
        env.PGServer.Server_Unregister_Cinematic_Event = function(token)
            confirm(token == handle)
            removed = removed + 1
            fire(cue, token)
        end
    end
    env.ClientGUIUtils = {}
    if fault ~= 'no_rpc' then
        env.ClientGUIUtils.Client_Start_Bark = function(all, id)
            confirm(all == true and id == cue)
            fire(id, handle)
            if fault == 'no_send' then
                error('queue')
            end
            sent = sent + 1
        end
    end
    return function(receipt, starts, side)
        local expected = side == 'A' and (not fault or fault == 'native' or fault == 'changed')
        confirm(sent == (expected and 1 or 0))
        if expected then
            fire('OTHER', handle)
            fire(cue, {})
            confirm(receipt() == 0 and starts() == 0 and removed == 0)
            env.PG.IsLoad = fault == 'changed'
        end
        if callback then
            fire(cue, handle)
            fire(cue, handle)
        end
        confirm(removed == ((expected or fault == 'no_send') and 1 or 0))
        return expected
    end
end
local function trial(result, fault, side)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local verify, starts = opening(env, side, fault)
    local receipt = install(env, result, fault)
    local signal = client(env, fault)
    local a, b, c = env.Main()
    if side == 'A' then
        env.Main()
    end
    local armed = signal(receipt, starts, side)
    local status = validate_call(receipt, side, fault, result, armed)
    local accepted = side == 'A' and result == true and not fault
    confirm(starts() == (accepted and 0 or 1))
    if not source and not armed then
        confirm(a == 7 and b == nil and c == 3)
    end
    observe(env, verify, side, status, accepted)
end
local function exercise()
    trial(true, nil, 'A')
    trial(false, nil, 'A')
    trial(nil, nil, 'A')
    for _, fault in ipairs({
        'load',
        'id',
        'edge',
        'error',
        'custom',
        'native',
        'missing',
        'no_listener',
        'no_unregister',
        'no_rpc',
        'no_handle',
        'no_send',
        'changed',
    }) do
        trial(true, fault, 'A')
    end
    if source then
        trial(true, nil, 'B')
    end
    print('Deep Front ' .. mode .. ': argument count, guards, refusal, destination (offline)')
end
exercise()
if not source then
    trial(true, 'setup', 'A')
    mode = 'omit'
    exercise()
end
