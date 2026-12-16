-- CI: synthetic stock boundary. Private build: extracted V2 + shipped sandbox + stock Main.
local path, source = arg[1] or 'mod/Data/luaversions/current/lua/', arg[2]
local load, sandbox, restricted, engine = assert(loadfile('tools/lua/harness.lua'))()(source)
local function noop() end
local function no()
    return false
end
-- Exercise the real dotted-name resolver and restricted require in the private build.
-- All native modules are doubles. No native calls or game state are available.
local stock = 'MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua'
if source then
    -- Other Setup functions require LuaJIT syntax and the native host, not Lua 5.1.
    local setup = { ScriptRootPath = '', string = string }
    local init = assert(io.open(source .. 'pglua/Init/Setup.lua', 'rb'))
    local resolver = assert(init:read('*a'):match('function PG_User_String%b().-\nend'))
    init:close()
    setfenv(assert(loadstring(resolver)), setup)()
    engine.PG_User_String, engine.PG_Print = setup.PG_User_String, noop
    engine.ReadTextFile = function(name)
        local file = assert(name:match('^lua/(.+)$'))
        assert(file == stock or file:match('^V2/[%w_/]+%.lua$'))
        local f = assert(io.open((file == stock and source .. 'lua/' or path) .. file, 'rb'))
        local text = f:read('*a')
        f:close()
        return text
    end
end
-- Pin independent names even in CI: a synthetic send by kind can otherwise
-- hide crossed subscriptions or a typo in the name used at registration.
local stock_signals = {
    added = 'ServerStrategicEventAdded',
    success = 'ServerStrategicEventCompletedSuccess',
    expired = 'ServerStrategicEventCompletedExpired',
    failed = 'ServerStrategicEventCompletedFailed',
}
local memory_signals = {
    round = 'ServerStrategicGameRoundAdvanced',
    ownership = 'ServerStrategicRegionOwnershipChanged',
    built = 'ServerStrategicTacticalObjectsBuilt',
    destroyed = 'ServerStrategicTacticalObjectsDestroyed',
    captured = 'ServerStrategicTacticalObjectsCaptured',
}

-- Private replay only: execute the stock Lua extractors against distinct typed
-- slot values. No engine bindings, registration side effects or user globals.
local function check_extractor(signals, name, fields)
    local start = 'LuaName%s*=%s*"' .. name .. '"'
    local _, n = signals:gsub(start, '')
    assert(n == 1, name)
    local definition = assert(signals:match(start .. '(.-return%s+data_table%s+end)%s*,'), name)
    assert(not definition:find('LuaName'), name)
    local code = assert(definition:match('Extractor%s*=%s*(function.*)$'), name)
    local slots, buffer = {}, {}
    for i, field in ipairs(fields) do
        slots[i - 1] = { kind = field[2], value = field[3] }
    end
    local function read(slot, kind)
        assert(slot.kind == kind, name .. ' expected ' .. kind)
        return slot.value
    end
    local env = {
        PG = { TempCString = buffer },
        PG_Get_CObject = function(obj)
            return obj
        end,
        pgmc_gamesignals = {
            LuaAPI_Get_Signal_CValue = function(data, index)
                return assert(data[index], name)
            end,
        },
        pgm_cluavalue = {
            Raw_Get_CValue_String_Value = function(slot, obj)
                obj.value = read(slot, 'string')
            end,
            Raw_Get_CValue_Int_Value = function(slot)
                return read(slot, 'int')
            end,
            Raw_Get_CValue_Double_Value = function(slot)
                return read(slot, 'double')
            end,
        },
        pgm_string = {
            CString_To_LuaString = function(obj)
                return obj.value
            end,
        },
    }
    local decode = setfenv(assert(loadstring('return ' .. code, '=' .. name)), env)()
    local result = decode(slots)
    for _, field in ipairs(fields) do
        assert(result[field[1]] == field[3], name .. '.' .. field[1])
    end
end
-- Exercise the private checker itself in public CI with original synthetic data.
do
    local fixture = [[LuaName="Pair", Extractor = function(slots)
        local data_table={}
        local read=pgm_cluavalue.Raw_Get_CValue_Int_Value
        local get=pgmc_gamesignals.LuaAPI_Get_Signal_CValue
        data_table.first=read(get(slots,0))
        data_table.second=read(get(slots,1))
        return data_table
    end,]]
    local pair = { { 'first', 'int', 19 }, { 'second', 'int', 32 } }
    check_extractor(fixture, 'Pair', pair)
    local swapped = fixture:gsub('slots,([01])', { ['0'] = 'slots,1', ['1'] = 'slots,0' })
    local wrong = fixture:gsub('Int_Value', 'Double_Value')
    assert(not pcall(check_extractor, swapped, 'Pair', pair))
    assert(not pcall(check_extractor, wrong, 'Pair', pair))
end
if source then
    local file = assert(io.open(source .. 'pglua/Utils/GameSignals.lua', 'rb'))
    local signals = file:read('*a')
    file:close()
    check_extractor(signals, memory_signals.round, { { 'Round', 'double', 19 } })
    check_extractor(
        signals,
        memory_signals.ownership,
        { { 'RegionID', 'int', 32 }, { 'FactionType', 'int', 2 } }
    )
    for _, kind in ipairs({ 'built', 'destroyed', 'captured' }) do
        check_extractor(signals, memory_signals[kind], {
            { 'ObjectType', 'string', 'FIRING_TRENCH_BASIC' },
            { 'Source', 'string', 'STRATEGIC_REGION_19' },
            { 'Dest', 'string', 'STRATEGIC_REGION_32' },
            { 'Count', 'double', 3 },
        })
    end
    for _, name in pairs(stock_signals) do
        check_extractor(signals, name, {
            { 'EventObjectType', 'string', 'EVENT_CHOICE_F1_01' },
            { 'RegionObjectType', 'string', 'STRATEGIC_REGION_19' },
            { 'CompletionContext', 'string', 'sample_context' },
            { 'StartingTurn', 'double', 18 },
            { 'PlayerChoiceIndex', 'double', 2 },
        })
    end
end
local function vm(options)
    local host = sandbox()
    local e = restricted and restricted:new():get_sandbox_env()
        or {
            type = type,
            tostring = tostring,
            string = string,
            math = math,
            assert = assert,
            ipairs = ipairs,
            pairs = pairs,
            pcall = pcall,
            next = next,
            error = error,
            table = table,
        }
    local calls, markers, subscriptions, loaded = {}, {}, {}, {}
    local round, stock_calls = options.round or 4, 0
    e.PG = { IsLoad = false }
    e.PG_Import = host.PG_Import
    e.print = function(line)
        markers[#markers + 1] = line
    end
    e.GetTime = function()
        return 1
    end
    if restricted then
        assert(e.math.randomseed)
        e.math.randomseed = noop
    end
    local game = e.PG_Import('Libs.PGGame')
    game.Get_Instance_Name = function()
        return 'V2_MEMORY_1916'
    end
    game.Get_Campaign_Game_Round = function()
        return round
    end
    game.Is_Object_In_State = no
    local misc = e.PG_Import('Design.Misc')
    misc.DialogBox_Display_Popup = function(id, text, handler)
        assert(options.receipt and e.V2_State.receipt_attempted == true and e.V2_Busy)
        assert(id == 'V2_front_memory_report' and handler == e.V2_DismissReceipt)
        assert(not debug.getupvalue(handler, 1) and not debug.getupvalue(e.V2_ShowReceipt, 1))
        calls[#calls + 1] = text
        if options.dialog_error then
            error('no dialog')
        end
        handler(id, 2)
    end
    misc.IsTutorialCampaign = no
    misc.GetPlayers = function()
        stock_calls = stock_calls + 1
        return { 1, 2 }
    end
    e.Is_Player_Human = function(id)
        return id == 1
    end
    e.Get_Player_Faction = function()
        return 'Faction1_Strategic'
    end
    e.Get_Player_Name = function()
        return 'AIPLAYER'
    end
    e.Set_Forwards_Barks = noop
    e.PG_Import('Design.AdvisorManager').RegisterSignals = noop
    function e.Register_Global_Signal(name, handler, params)
        if handler ~= e.V2_Signal then
            return {}
        end
        if options.fail == params.kind then
            return nil
        end
        assert(not subscriptions[params.kind] and not e.PG.IsLoad)
        assert(debug.getupvalue(handler, 1) == nil)
        subscriptions[params.kind] = { name = name, handler = handler, params = params }
        return params.kind
    end
    e.Unregister_Global_Signal = function(handle)
        subscriptions[handle] = nil
    end
    local function record(action, region, id)
        assert(action == 'add' or action == 'remove')
        assert(id == 'V2_front_memory_BrokenApproaches')
        calls[#calls + 1] = action .. ':' .. region
        if options.reply then
            return options.reply(action)
        end
        return true
    end
    local restricted_require = e.require
    local function read_module(key)
        local file = key:gsub('%.', '/') .. '.lua'
        if restricted then
            return restricted_require(key)
        end
        if file == stock then
            e.PGGame, e.Misc = game, misc
            e.TGWStrategicEventManager = { CampaignInstances = { CAMPAIGN_STRATEGIC_ALLIES_01 = 3 } }
            e.Main = function()
                stock_calls = stock_calls + 1
            end
            return true
        end
        assert(key:match('^V2%.'))
        return load(path .. file, e)
    end
    function e.require(key)
        assert(not loaded[key] or (e.PG.IsLoad and key:match('^V2%.')), key)
        loaded[key] = true
        local value = read_module(key)
        if key == 'V2.Config' then
            assert(value.effects == false and value.enabled == (arg[3] == 'observer' or arg[3] == 'receipt'))
            assert(value.receipt == (arg[3] == 'receipt'))
            value.receipt = options.receipt == true
            value.enabled = not options.off
        end
        return value
    end
    load(path .. 'MapScripts/V2_Campaign.lua', e)
    assert(e.Misc == misc and e.PGGame == game) -- private validation relies on the stock imports
    local rt = e.V2_Runtime
    for _, library in ipairs({
        rt.hooks,
        rt.core,
        rt.core.operations,
        rt.util,
        rt.store,
        rt.modules[1].rule,
        rt.log,
    }) do
        for k, v in pairs(library) do
            if type(v) == 'function' then
                assert(debug.getupvalue(v, 1) == nil, k)
            end
        end
    end
    assert(not rt.apply)
    -- Synthetic effect trials supply a recording adapter *outside* the observer.
    if options.restore then
        e.PG.IsLoad = true
        e.V2_State = rt.util.copy(options.restore.state)
        for kind, name in pairs(options.restore.names) do
            subscriptions[kind] = { name = name, handler = e.V2_Signal, params = { kind = kind } }
        end
    end
    e.Main()
    rt = e.V2_Runtime
    if options.writes and e.V2_State then
        rt.config.effects, rt.apply = true, record
    end
    assert(stock_calls == 1 and e.TGWStrategicEventManager.CampaignInstances.V2_MEMORY_1916 == 3)
    if source and not options.restore then
        assert(next(e.TGWStrategicEventManager.StrategicEventsList))
    end
    if options.off or options.fail then
        assert(not e.V2_State and not next(subscriptions))
        return
    end
    if options.reject_legacy then
        assert(not e.V2_State and markers[#markers] == 'V2 memory disabled: initialization')
        subscriptions.destroyed.handler({}, subscriptions.destroyed.params)
        assert(markers[#markers] == 'V2 memory disabled: initialization')
        return
    end
    for kind, name in pairs(memory_signals) do
        assert(subscriptions[kind].name == name, kind)
    end
    local count = 0
    for _ in pairs(subscriptions) do
        count = count + 1
    end
    assert(count == 9) -- no generic completion subscription
    for kind, name in pairs(stock_signals) do
        assert(subscriptions[kind].name == name)
    end
    local function send(kind, data)
        local sub = assert(subscriptions[kind])
        sub.handler(data, sub.params)
        assert(markers[#markers] ~= 'V2 memory signal error')
    end
    local function advance(n)
        round = n or round + 1
        send('round', { Round = round })
    end
    local function reload()
        e.PG.IsLoad = true
        local saved = e.V2_State
        if options.writes then
            -- Test loads of the hypothetical active mode directly; the observer rejects them.
            e.V2_State = rt.hooks.start(
                rt,
                round,
                saved,
                true,
                e.Register_Global_Signal,
                e.Unregister_Global_Signal,
                e.V2_Signal
            )
        else
            e.Main()
            rt = e.V2_Runtime
        end
        assert(e.V2_State and e.V2_State ~= saved and e.V2_State.round == round)
    end
    local function snapshot()
        local names = {}
        for kind, sub in pairs(subscriptions) do
            names[kind] = sub.name
        end
        return { state = rt.util.copy(e.V2_State), names = names }
    end
    return e, send, advance, reload, calls, markers, snapshot
end

local a, b, c = 'STRATEGIC_REGION_19', 'STRATEGIC_REGION_20', 'STRATEGIC_REGION_32'
local trench, bunker = 'FIRING_TRENCH_BASIC_01', 'TRENCH_RESERVE_BUNKER'
local function report(from, to, n, name)
    return { Source = from, Dest = to, Count = n, ObjectType = name or trench }
end
do
    local e, send, tick, _, calls = vm({ receipt = true })
    e.V2_Runtime.modules[1].data.receipt = nil
    send('destroyed', report(a, b, 2))
    tick()
    assert(#calls == 0 and e.V2_State.receipt_attempted == false)
end
-- Exercise both directions, one-shot reservation, control and reload boundaries.
for _, edge in ipairs({ { a, b, '19_20' }, { b, a, '20_19' }, { a, c, '19_32' }, { c, a, '32_19' } }) do
    local e, send, tick, reload, calls, _, snapshot = vm({ receipt = true })
    local function loss()
        send('destroyed', report(edge[1], edge[2], 2))
    end
    tick() -- empty advance
    loss()
    send('ownership', { RegionID = 19 })
    tick()
    loss()
    tick(8) -- skipped round
    loss()
    reload()
    assert(#calls == 0 and e.V2_State.receipt_attempted == false)
    local before = snapshot()
    tick()
    assert(#calls == 1 and calls[1] == 'TEXT_V2_REPORT_' .. edge[3] and e.V2_State.receipt_attempted)
    reload()
    loss()
    tick()
    assert(#calls == 1)
    local _, _, advance, _, restored = vm({ round = 8, receipt = true, restore = before })
    advance()
    assert(#restored == 1 and restored[1] == calls[1])
    vm({ round = 8, restore = before, reject_legacy = true }) -- no cross-mode loads
    before.state.receipt_attempted = nil
    vm({ round = 8, receipt = true, restore = before, reject_legacy = true })
end
do
    local e, send, tick, reload, calls, log = vm({ receipt = true, dialog_error = true })
    for i = 1, 2 do
        send('destroyed', report(a, b, 2))
        send('destroyed', report(c, a, 2)) -- first destination in stable order
        tick()
        assert(e.V2_State.receipt_attempted and #calls == 1 and calls[1] == 'TEXT_V2_REPORT_32_19')
        if i == 1 then
            assert(log[#log] == 'V2 memory ignored receipt r=5')
        end
        reload()
    end
end
vm({ off = true })
-- Failure at any slot must roll back every earlier registration.
for kind in pairs(memory_signals) do
    vm({ fail = kind })
end
for kind in pairs(stock_signals) do
    vm({ fail = kind })
end
-- Deliberately no reducer or start API for stock observations, including
-- duplicated and contradictory signals around a qualifying memory report.
do
    local e, send, tick, _, calls, log, snapshot = vm({})
    send('destroyed', report(a, c, 2))
    local saved = snapshot()
    local function card(context, start, name)
        return {
            EventObjectType = name or 'event_choice_f1_01',
            CompletionContext = context,
            StartingTurn = start,
            PlayerChoiceIndex = 1,
            RegionObjectType = 'untrusted\ntext',
        }
    end
    local dispatch = e.V2_Runtime.core.dispatch
    e.V2_Runtime.core.dispatch = function()
        error('stock signal reached core')
    end
    local n = #log
    for i, pair in ipairs({
        { 'added', 'None' },
        { 'added', 'Invalid' },
        { 'success', 'Success' },
        { 'success', 'SUCCESS' },
        { 'expired', 'Expired' },
        { 'failed', 'Failed' },
    }) do
        send(pair[1], card(pair[2], 3))
        assert(
            log[n + i]
                == 'V2 memory stock '
                    .. pair[1]
                    .. ' r=4 EVENT_CHOICE_F1_01 start=3 context='
                    .. pair[2]:upper()
        )
    end
    for _, bad in ipairs({
        card('Expired', 3),
        card('Success', 5),
        card('Success', 1.5),
        card('Success', 0 / 0),
        card('Success', 3, 'EVENT_'),
        card('Success', -1),
        card('Success', nil),
        card(nil, 3),
        card('Success', 3, 'EVENT_RAW\n'),
        card('Success', 3, 'V2_CRISES_AUS_BALLOT'),
        card('Success', 3, 'EVENT_' .. string.rep('x', 91)),
    }) do
        send('success', bad)
        assert(log[#log] == 'V2 memory ignored success r=4')
    end
    send('added', card('Success', 3))
    assert(log[#log] == 'V2 memory ignored added r=4')
    for _, kind in ipairs({ 'success', 'expired', 'failed' }) do
        send(kind, card('Invalid', 3))
        assert(log[#log] == 'V2 memory ignored ' .. kind .. ' r=4')
    end
    -- Native round may move first. The observation must not advance memory.
    e.PGGame.Get_Campaign_Game_Round = function()
        return 5
    end
    send('added', card('None', 0))
    assert(log[#log] == 'V2 memory stock added r=5 EVENT_CHOICE_F1_01 start=0 context=NONE')
    assert(e.V2_State.round == 4)
    e.V2_Runtime.core.dispatch = dispatch
    tick()
    assert(#calls == 0 and log[#log] == 'V2 memory candidate ' .. c .. ' confirmed=false from=' .. a .. ' r=5')
    local _, emit, advance, _, restored_calls, lines = vm({ restore = saved })
    emit('expired', card('Expired', 4))
    assert(lines[#lines] == 'V2 memory stock expired r=4 EVENT_CHOICE_F1_01 start=4 context=EXPIRED')
    advance()
    assert(#restored_calls == 0 and lines[#lines] == log[#log])
    -- A persisted pre-trace VM still has the five original subscriptions.
    assert(saved.state.version == 3)
    saved.state.version = 2
    vm({ restore = saved, reject_legacy = true })
    saved.state.version = 1
    for kind in pairs(stock_signals) do
        saved.names[kind] = nil
    end
    vm({ restore = saved, reject_legacy = true })
end
-- Stale sandbox tables must not control restored policy, even when signals survive.
do
    local opts = {}
    local e, send, _, reload, _, log = vm(opts)
    local previous = e.V2_Runtime
    previous.config.enabled, previous.config.effects = false, true
    previous.apply = noop
    previous.modules[1].data.effect = 'STALE'
    previous.modules[1].data.regions[a] = nil
    reload()
    local current = e.V2_Runtime
    assert(current ~= previous and current.config.enabled and not current.config.effects and not current.apply)
    assert(
        current.modules[1].data.effect == 'V2_front_memory_BrokenApproaches'
            and current.modules[1].data.regions[a] == 19
    )
    local n = #log
    current.config.enabled = false
    send('destroyed', report(a, b, 2))
    assert(#log == n and not next(e.V2_State.slots.front_memory.data))
    current.config.enabled, opts.off = true, true
    e.Main()
    assert(not e.V2_State and not e.V2_Runtime.config.enabled)
    send('destroyed', report(a, b, 2))
    assert(#log == n)
end
do
    local e, send, advance, _, calls, log = vm({})
    local rt = e.V2_Runtime
    rt.config.log_prefix = 'fixture '
    local n = #log
    e.V2_Signal({}, nil)
    e.V2_Signal({}, { kind = 'bad raw text' })
    send('round', { Round = 99 })
    send('destroyed', report('bad raw text', b, 2))
    for i, kind in ipairs({ 'unknown', 'unknown', 'round', 'destroyed' }) do
        assert(log[n + i] == 'fixture ignored ' .. kind .. ' r=4')
    end
    assert(e.V2_State.round == 4 and not next(e.V2_State.slots.front_memory.data))
    local dispatch = rt.core.dispatch
    local nested = 0
    rt.core.dispatch = function(...)
        nested = nested + 1
        if nested == 1 then
            send('destroyed', report(a, b, 2))
        end
        dispatch(...)
    end
    send('built', report(b, a, 1))
    rt.core.dispatch = dispatch
    assert(nested == 1 and not e.V2_Busy)
    advance()
    assert(not log[#log]:match('candidate'))
    rt.config.effects = true
    assert(not pcall(rt.store.start, rt, 5, nil, false))
    send('destroyed', report(a, b, 2))
    advance()
    assert(#calls == 0 and not next(e.V2_State.active))
end
do
    local e, send, tick = vm({ receipt = true })
    local rt, root = e.V2_Runtime, e.V2_State
    send('destroyed', report(a, c, 2))
    rt.core.dispatch(rt, root, { kind = 'ownership', round = 5, region = c })
    assert(root.round == 4 and root.slots.front_memory.disabled)
    tick()
    assert(not root.receipt_attempted)
end
-- A native ownership report can arrive while the getter has changed but the
-- ordered round callback has not. Never let an older candidate slip through.
for _, case in ipairs({ 'ahead', 'behind', 'throw', 'invalid', 'missing', 'bad_id', 'no_data' }) do
    local e, send, tick, reload, calls, log = vm({ receipt = true })
    local getter = e.PGGame.Get_Campaign_Game_Round
    local function read()
        if case == 'ahead' then
            return 5
        end
        if case == 'behind' then
            return 3
        end
        if case == 'throw' then
            error('private exception')
        end
        if case == 'invalid' then
            return 'private value'
        end
        if case == 'missing' then
            return nil
        end
        return getter()
    end
    send('destroyed', report(a, c, 2))
    e.PGGame.Get_Campaign_Game_Round = read
    if case == 'throw' or case == 'invalid' or case == 'missing' then
        send('destroyed', report(a, c, 2))
        assert(log[#log] == 'V2 memory ignored destroyed r=-' and not e.V2_State.slots.front_memory.disabled)
    end
    local change = { RegionID = case == 'bad_id' and -1 or 32 }
    if case == 'no_data' then
        change = nil
    end
    local n = #log
    send('ownership', change)
    send('ownership', change)
    assert(#log == n + 3 and log[n + 1] == 'V2 memory disabled front_memory confirmed=false')
    local r = ({ ahead = '5', behind = '3', bad_id = '4', no_data = '4' })[case] or '-'
    assert(log[n + 2] == 'V2 memory ignored ownership r=' .. r and log[n + 3] == log[n + 2])
    assert(e.V2_State.round == 4 and e.V2_State.slots.front_memory.disabled)
    e.PGGame.Get_Campaign_Game_Round = getter
    reload()
    tick()
    send('destroyed', report(a, c, 2))
    tick()
    assert(#calls == 0 and e.V2_State.receipt_attempted == false and e.V2_State.slots.front_memory.disabled)
    send('added', { EventObjectType = 'EVENT_TEST', StartingTurn = 6, CompletionContext = 'None' })
    assert(log[#log] == 'V2 memory stock added r=6 EVENT_TEST start=6 context=NONE')
end
do
    local e, send, tick, reload, calls = vm({ writes = true })
    send('destroyed', report(a, b, 2))
    tick()
    local rt = e.V2_Runtime
    -- An unrelated slot that does not subscribe to ownership must survive.
    rt.modules[2] = { rule = { id = 'other', events = {} } }
    e.V2_State.slots.other = { data = {} }
    send('ownership', {})
    assert(e.V2_State.slots.front_memory.disabled and not e.V2_State.slots.other.disabled)
    rt.modules[2], e.V2_State.slots.other = nil, nil
    reload()
    tick()
    assert(
        #calls == 2 and calls[1] == 'add:' .. b and calls[2] == 'remove:' .. b and not next(e.V2_State.active)
    )
end
-- Transfer only plain state and subscription names into independent, newly loaded VMs.
-- No native serialization or restored stock state is simulated here.
do
    local original, send, advance, _, _, log, snapshot = vm({})
    send('destroyed', report(a, b, 2))
    local saved = snapshot()
    advance()
    local candidate = log[#log]
    assert(candidate:match('candidate ' .. b))
    for attempt = 1, 2 do
        local restored, emit, tick, reload, calls, lines = vm({ restore = saved })
        assert(restored.V2_Runtime ~= original.V2_Runtime and lines[#lines]:match('restore r=4'))
        assert(restored.V2_State and restored.V2_State ~= saved.state)
        -- First restore must qualify without any new input. Second sees a duplicate.
        if attempt == 2 then
            emit('destroyed', report(a, b, 2))
        end
        tick()
        assert(lines[#lines] == candidate and #calls == 0)
        reload()
        tick(5)
        tick()
        local count = 0
        for _, line in ipairs(lines) do
            if line == candidate then
                count = count + 1
            end
        end
        assert(count == 1 and #calls == 0)
    end
    local fresh, _, tick, _, _, lines = vm({})
    tick()
    assert(not next(fresh.V2_State.slots.front_memory.data) and lines[#lines] ~= candidate)
end
do
    local e, send, advance, _, calls, log = vm({})
    for _, r in ipairs({ report(b, a, 2), report(a, b, 2), report(a, c, 2) }) do
        send('destroyed', r)
    end
    advance()
    assert(#calls == 0 and not next(e.V2_State.active))
    assert(log[#log - 1]:match('candidate ' .. a) and log[#log]:match('candidate ' .. b))
end
do
    local e, send, advance, reload, calls = vm({ writes = true })
    for _, r in ipairs({
        {},
        report(b, a, 2, 'UNKNOWN'),
        report(a, a, 5),
        report(b, c, 9),
        report(b, a, 1.5),
        report(a, b, -1),
        report(a, b, 0),
        report(a, b, 0 / 0),
        report(c, a, math.huge),
        report('bad\n', a, 2),
    }) do
        send('destroyed', r)
    end
    assert(not next(e.V2_State.slots.front_memory.data))
    send('captured', report(a, b, 5, bunker))
    send('built', report(a, b, 10))
    send('destroyed', report(b, a, 1))
    reload()
    send('destroyed', report(b, a, 1))
    send('destroyed', report(b, a, 1, 'FIRING_TRENCH_BASIC_02'))
    advance()
    advance() -- auto-resolve without reports
    assert(#calls == 0)
    send('destroyed', report(a, b, 2))
    send('destroyed', report(a, b, 1))
    send('destroyed', report(c, a, 1, bunker:lower()))
    send('destroyed', report(b, a, 2))
    send('destroyed', report(a, c, 2))
    reload()
    advance()
    reload()
    reload()
    advance(7)
    assert(#calls == 2 and calls[1] == 'add:' .. a and calls[2] == 'add:' .. b)
    assert(e.V2_State.active[a].confirmed and not e.V2_State.active[c])
    send('destroyed', report(a, b, 3))
    advance()
    assert(
        #calls == 4
            and calls[3] == 'remove:' .. a
            and calls[4] == 'remove:' .. b
            and not next(e.V2_State.active)
    )
    send('destroyed', report(a, b, 2))
    for _, side in ipairs({ 11, 12, 11 }) do
        send('ownership', { RegionID = 19, FactionType = side })
    end
    send('destroyed', report(c, a, 2))
    advance()
    send('destroyed', report(a, b, 2))
    advance(12)
    assert(#calls == 4)
end
for _, answer in ipairs({ false, 'unknown', 'throws' }) do
    local opts = {
        writes = true,
        reply = function()
            if answer == 'throws' then
                error('native error')
            end
            if answer == 'unknown' then
                return nil
            end
            return answer
        end,
    }
    local e, send, advance, reload, calls = vm(opts)
    send('destroyed', report(a, c, 1, bunker))
    advance()
    assert(#calls == 1)
    if answer == false then
        assert(not next(e.V2_State.active))
    else
        assert(e.V2_State.active[c].confirmed == false)
        reload()
        advance()
        assert(calls[2] == 'remove:' .. c and e.V2_State.active[c])
        opts.reply = nil
        advance()
        assert(calls[3] == 'remove:' .. c and not next(e.V2_State.active))
    end
end
do
    local e, send, advance, reload, calls = vm({ writes = true })
    local rt = e.V2_Runtime
    local rule = rt.modules[1].rule
    local step = rule.step
    send('destroyed', report(a, b, 2))
    advance()
    rule.step = function(state, event, cfg)
        cfg.regions[a], event.round, state.bad = nil, 77, true
        error('failed module')
    end
    send('destroyed', report(b, a, 2))
    rule.step = step
    assert(e.V2_State.slots.front_memory.disabled and rt.modules[1].data.regions[a] == 19)
    advance()
    reload()
    assert(#calls == 2 and calls[2] == 'remove:' .. b and not next(e.V2_State.active))
end
for _, damage in ipairs({
    function(s)
        s.round = 1
    end,
    function(s)
        s.version = 99
    end,
    function(s)
        s.slots.front_memory.version = 3
    end,
    function(s)
        s.slots.front_memory.data = { round = 4 }
    end,
    function(s)
        s.active[a] = { owner = 'front_memory', expires = 5, confirmed = true }
    end,
    function(s)
        s.bad = s
    end,
    function(s)
        s.bad = math.huge
    end,
    function(s)
        s.bad = noop
    end,
    function(s)
        s.bad = string.rep('x', 129)
    end,
    function(s)
        s.active[a] = { owner = 'unknown' }
    end,
}) do
    local e = vm({})
    damage(e.V2_State)
    e.PG.IsLoad = true
    e.Main()
    assert(e.V2_State == nil)
end
print('Front memory: offline reducer, callback and plain-state checks only')
