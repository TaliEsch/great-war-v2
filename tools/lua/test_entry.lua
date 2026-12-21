-- Probe only. Even in private mode, no native initialization, RPC, orders or timing claims.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted = host_fixture(source)
local root = dir and dir .. 'AI/' or 'tools/lua/'
local live = 'GAME_PHASE_TACTICAL_BATTLE'

local function test_perception()
    local probe = load(root .. 'V2_TESTPerception.lua', sandbox())
    local data = { AIPlayer = 3, Assets = {} }
    local wire = { owner = 4, distance = 200 }
    local game = {
        Is_Object_Valid = function(w)
            return w == wire
        end,
        Get_Object_Owner_Player = function(w)
            return w.owner
        end,
    }
    local ctx = {
        game = game,
        data = function()
            return data
        end,
    }
    local util = {
        is_tank_kind = function(kind)
            return kind == 'tank'
        end,
        obj_dist = function(_, ref, w)
            confirm(ref == 7)
            return w.distance
        end,
    }
    local function sees(kind)
        return probe.enemy_wire(ctx, 7, kind or 'infantry', util)
    end
    confirm(not sees())
    data.Assets.TrackedEnemyWire = { {}, wire }
    confirm(sees() and not sees('tank'))
    wire.owner = 3
    confirm(not sees())
    wire.owner, wire.distance = 4, 200.01
    confirm(not sees())
    local seen = {}
    local function add(ref)
        seen[ref] = true
    end
    probe.owned(data, add)
    confirm(not next(seen))
    data.MyControlPoints = { 4, 7 }
    probe.owned(data, add)
    confirm(seen[4] and seen[7])
end

local function test_persona()
    local observe = load(root .. 'V2_TESTPersona.lua', sandbox())
    local gd = { OffensiveMode = true, V2PersonaId = 'IRON_BASTION' }
    local params = { persona_id = gd.V2PersonaId, free_vision = false, fog_honest = true }
    local got
    local function emit(key)
        got = key
    end
    local function nop() end
    local strategy = { install = nop, on_init = nop, rehydrate = nop }
    local function expect(reload, key, passed)
        got = nil
        confirm(observe(strategy, {}, params, reload, gd, emit) == passed)
        confirm(got == 'AI.V2_TEST_' .. key)
    end
    expect(false, 'attack_bastion', true)
    gd.OffensiveMode = false
    expect(false, 'defend_bastion', true)
    expect(true, 'reload_bastion', true)
    params.free_vision = true
    expect(false, 'defend_fault', false)
    params.free_vision = false
    params.persona_id = 'SIEGE_BREAKER'
    expect(false, 'defend_fault', false)
    gd.V2PersonaId = params.persona_id
    strategy.rehydrate = error
    expect(true, 'reload_fault', false)
    strategy.install = error
    expect(false, 'defend_fault', false)
end

local function measure_env(env, receipts)
    local libs = sandbox()
    env.PG_Import = libs.PG_Import
    libs.PG_Import('Design.Timer').Create = function()
        return { Start = function() end }
    end
    env.PG = {}
    env.GetTime = function()
        return 31
    end
    env.require = function(key)
        local path = key:gsub('%.', '/') .. '.lua'
        if key == 'AI.TGWAI' or key:match('^AI%.AI%w+$') then
            return load(source .. 'lua/' .. path, env)
        elseif key:match('^AI%.data%.') then
            return {}
        elseif key:match('^AI%.V2_TEST_') then
            receipts[#receipts + 1] = key
        end
        return load(dir .. path, env)
    end
end

local function measure(offense)
    local env, receipts = restricted:new():get_sandbox_env(), {}
    measure_env(env, receipts)
    env.require('AI.V2_BestAI_Tactical')
    confirm(env.InitializeAI == env.V2_BestAI_InitializeAI and type(env.InitializeAI) == 'function')
    local gd = { PlayerFaction = 'Faction2', OffensiveMode = offense }
    env.AIData = gd
    confirm(env.V2_BestAI_ActivateFromAIData(false), receipts[1])
    local key =
        confirm(receipts[1]:match(offense and '^AI%.V2_TEST_attack_(%w+)$' or '^AI%.V2_TEST_defend_(%w+)$'))
    confirm(
        key ~= 'fault'
            and gd.Currency_CampaignMinimumSupplement == 0
            and gd.Currency_SpurPurchaseMinimumSupplement == 0
    )
    confirm(
        gd.Currency_TrenchPurchaseMinimumSupplement == 0
            and gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement == 0
    )
    confirm(env.V2_BestAI_ActivateFromAIData(false) and #receipts == 1)
    confirm(env.V2_BestAI_ActivateFromAIData(true) and receipts[2] == 'AI.V2_TEST_reload_' .. key)
end

local function measured_wire()
    local env = restricted:new():get_sandbox_env()
    measure_env(env, {})
    local u = env.require('AI.V2_Strategies.attack_utils')
    local data = {
        AIPlayer = 4,
        ObjectsToTrack = { foot = 'INFANTRY', armor = 'TANK_LIGHT' },
        Assets = { TrackedEnemyWire = { 200 } },
    }
    local function identity(x)
        return x
    end
    local function constant()
        return 100
    end
    local game = {
        Is_Object_In_State = function(_, key)
            confirm(key == 'UnderSuppression')
            return false
        end,
        Get_Object_X = identity,
        Get_Object_Y = constant,
        Get_Company_Health = constant,
        Get_Company_Max_Health = constant,
        Get_Object_Type_Name = function(ref)
            return ref == 0 and 'foot' or 'armor'
        end,
        Is_Object_Valid = function()
            return true
        end,
        Get_Object_Owner_Player = identity,
    }
    local ctx = {
        game = game,
        data = function()
            return data
        end,
    }
    local companies = { { gameReference = 0 }, { gameReference = 1 } }
    local stats = u.compute_force_stats(ctx, companies)
    confirm(stats.in_wire == 1 and stats.tanks == 1 and stats.alive == 2)
    data.Assets.TrackedEnemyWire = { 201 }
    confirm(u.compute_force_stats(ctx, companies).in_wire == 0)
end

local function measured_points()
    local env = restricted:new():get_sandbox_env()
    measure_env(env, {})
    local u = env.require('AI.V2_Strategies.tactical_utils')
    local function identity(ref)
        return ref
    end
    local game = {
        Is_Object_In_State = function(_, key)
            confirm(key == 'ScoreTrackCapturePoint')
            return true
        end,
        Get_Object_ID = identity,
        Get_Object_X = identity,
        Get_Object_Y = identity,
        Get_Capture_Point_Owning_Team = identity,
        Get_Player_Team_ID = identity,
        Is_Object_Valid = function(ref)
            return ref ~= 0
        end,
    }
    local data = {
        AIPlayer = 5,
        MyHQTrench = 11,
        MyControlPoints = { 0, 5, 11 },
        AttackTargets = { Targets = { 9, 5 } },
    }
    local points = u.collect_capture_points({ game = game }, data)
    confirm(#points == 2)
    for _, cp in pairs(points) do
        confirm(cp.owned_by_ai == (cp.id == 5) and (cp.id == 5 or cp.id == 9))
    end
end

if arg[3] == 'ai' then
    test_perception()
    measured_points()
    measured_wire()
    measure(true)
    measure(false)
    print('Tactical drill: both roles and reactivation; no native orders or save')
    return
elseif not dir then
    test_persona()
    test_perception()
end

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
