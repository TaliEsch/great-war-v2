-- Probe only. Even in private mode, no native initialization, RPC, orders or timing claims.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted = host_fixture(source)
local root = dir and dir .. 'AI/' or 'tools/lua/'
local live = 'GAME_PHASE_TACTICAL_BATTLE'

local function players(env, strategic, fault)
    local ai, human = {}, {}
    local suffix = strategic and '_Strategic' or ''
    env.PGAI = {
        Get_Local_Player = function()
            return fault == 'wrong' and human or ai
        end,
    }
    env.PGGame = {
        Get_First_Player_Of_Faction = function(id)
            if id == 11 then
                return human
            end
        end,
        Get_Is_Campaign = function()
            return fault ~= 'skirmish'
        end,
        Get_Is_Human_Attacker = function()
            return fault ~= 'defence'
        end,
        Is_Object_Valid = function(ref)
            return ref == ai or ref == human and fault ~= 'invalid'
        end,
        Is_Player_Human = function(ref)
            if fault == 'unreadable' then
                error('missing')
            end
            return ref == human or fault == 'human'
        end,
        Get_Player_Faction = function(ref)
            if fault == 'mirror' then
                return 'Faction1' .. suffix
            end
            return (ref == ai and 'Faction2' or 'Faction1') .. suffix
        end,
    }
    local state = { AIPlayer = ai, HumanPlayer = human, TutorialActive = fault == 'tutorial' }
    if strategic then
        env.TGWStrategicAI = state
        state.CampaignNumber = fault == 'campaign' and 1 or 3
        state.StartingTurn, state.GameRound, state.Precipitation = 18, fault == 'later' and 19 or 18, 0
    else
        env.AIData, env.EventManager = state, { GameplayData = fault == 'manager' and {} or state }
        state.GamePhase = 'DEPLOYMENT'
    end
    return state
end

local function adapter(env, track, fault)
    local libs = sandbox()
    local frames = libs.PG_Import('Libs.FrameUpdate')
    frames.Get_Registered_Funcs = function()
        return fault == 'idle' and {} or { [confirm] = true }
    end
    frames.Register_Function = function(fn)
        track.registrations = track.registrations + 1
        track.callback, track.armedAt = fn, track.calls
    end
    frames.Unregister_Function = function(fn)
        track.removed = fn
        if fault == 'unregister' then
            error('stop')
        end
    end
    libs.PG_Import('Libs.Client.ClientObjectivesDisplay').Add_Objective = function(who, id, text)
        track.sent = track.sent + 1
        track.who, track.id, track.text = who, id, text
        if fault == 'send' then
            error('no client')
        end
    end
    env.PG_Import = libs.PG_Import
    env.PG = { IsLoad = fault == 'load' or nil }
end

local function entry(strategic, fault)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local record = { calls = 0, imports = 0, registrations = 0, sent = 0 }
    local name = strategic and 'TGWStrategicAI' or 'TGWAI'
    adapter(env, record, fault)
    local function stub(...)
        if fault == 'stock' then
            error('stock init error')
        end
        record.calls = record.calls + 1
        return ...
    end
    env.require = function(module)
        if module == 'AI.V2_TESTEntry' then
            load(root .. 'V2_TESTEntry.lua', env)
        elseif module == 'AI.' .. name then
            record.imports = record.imports + 1
            if source then
                load(source .. 'lua/AI/' .. name .. '.lua', env)
                confirm(type(env.InitializeAI) == 'function' and type(env.UpdateAI) == 'function')
            end
            env.InitializeAI = stub
            if fault == 'import' then
                return 'stock error'
            end
        elseif module == 'AI.AICommon' then
            load(source .. 'lua/AI/AICommon.lua', env)
        else
            return {}
        end
        return true
    end
    load(root .. 'V2_TEST' .. (strategic and 'Strategic' or 'Tactical') .. '.lua', env)
    confirm(record.imports == 1 and record.registrations == 0)
    return env, record, stub
end

local function open(env, track, fault)
    if fault == 'stock' then
        local ok, reason = pcall(env.InitializeAI)
        confirm(not ok and string.find(reason, 'stock init error') and track.registrations == 0)
        return false
    end
    local a, b, c = env.InitializeAI(12, nil, 'forward')
    confirm(track.calls == 1 and a == 12 and b == nil and c == 'forward')
    if fault == 'load' or fault == 'idle' then
        confirm(track.registrations == 0)
        return false
    end
    confirm(track.registrations == 1 and track.armedAt == 1)
    if fault == 'expiry' then
        env.V2_EntryFrames = 2
    end
    track.callback()
    confirm(track.sent == 0 and track.removed == nil and track.callback == env.V2_EntryFrame)
    return true
end

local function progress(env, track, state, strategic, fault)
    if fault == 'reload' then
        env.PG.IsLoad = true
    end
    state.GamePhase = fault == 'phase' and 'DEPLOYMENT' or live
    state.AllMyArtillery = {}
    track.callback()
    confirm(track.sent == 0)
    state.GameplayStarted, state.Precipitation = true, 0.2
    track.callback()
    if not track.removed then
        confirm(track.sent == 0)
        env.V2_EntryFrames = 1
        track.callback()
    end
    confirm(track.removed == track.callback and env.V2_EntryFrames == nil)
    track.callback()
    env.InitializeAI(12)
    confirm(track.calls == 2 and track.registrations == 1)
    if fault == 'valid' or fault == 'send' then
        local label = strategic and 'M1-S' or 'M1-T'
        confirm(track.sent == 1 and track.who == state.HumanPlayer)
        confirm(track.id == 'V2_TEST_' .. label and track.text == label)
    else
        confirm(track.sent == 0)
    end
end

local function replay(role, fault)
    local env, track, stub = entry(role, fault)
    if fault == 'import' then
        confirm(env.InitializeAI == stub and not env.V2_EntryStock)
        return
    end
    confirm(env.V2_EntryStock == stub)
    local state = players(env, role, fault)
    if open(env, track, fault) then
        progress(env, track, state, role, fault)
    end
end
for _, role in ipairs({ true, false }) do
    for _, fault in ipairs({
        'valid',
        'import',
        'stock',
        'wrong',
        'invalid',
        'unreadable',
        'human',
        'mirror',
        'tutorial',
        'load',
        'idle',
        'reload',
        'send',
        'unregister',
        'expiry',
    }) do
        replay(role, fault)
    end
end
for _, fault in ipairs({ 'campaign', 'later' }) do
    replay(true, fault)
end
for _, fault in ipairs({ 'skirmish', 'defence', 'manager', 'phase' }) do
    replay(false, fault)
end
print('M1: disjoint AI entry and passive receipt controls')
