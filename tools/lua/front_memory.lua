-- CI: synthetic stock boundary. Private build: extracted V2 + shipped sandbox + stock Main.
local host_fixture, confirm, support = dofile('tools/lua/harness.lua')
local path, source = arg[1] or 'mod/Data/luaversions/current/lua/', (arg[2] or ''):match('.+')
local home = arg[3] == 'front'
local function campaign_script(file)
    return home
        and (
            file == 'MapScripts/V2_MarchLaunch.lua'
            or file == 'MapScripts/V2_Return.lua'
            or file == 'MapScripts/V2_MarchRules.lua'
        )
end
local load, sandbox, restricted, engine = host_fixture(source)
local ornes = arg[3] == 'ornes' or arg[3] == 'about'
local second = ({
    about = true,
    recovery = true,
    ornes = true,
    network = true,
    landing = true,
    deepfront = true,
    c3 = true,
    c4 = true,
    c5 = true,
    c6 = true,
})[arg[3]] == true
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
        confirm(
            file == stock
                or campaign_script(file)
                or second and file == 'MapScripts/V2_TESTReturn.lua'
                or (arg[3] == 'recovery' or ornes) and file == 'MapScripts/V2_TESTWatch.lua'
                or file:match('^V2/[%w_/]+%.lua$')
                or ornes and file == 'MapScripts/V2_TESTCrossing.lua'
                or file == 'MapScripts/V2_TESTSettlement.lua'
        )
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
    if not next(fields) then
        confirm(not next(result), name)
    end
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
    confirm(not pcall(check_extractor, swapped, 'Pair', pair))
    confirm(not pcall(check_extractor, wrong, 'Pair', pair))
end
if source then
    local file = assert(io.open(source .. 'pglua/Utils/GameSignals.lua', 'rb'))
    local signals = file:read('*a')
    file:close()
    check_extractor(signals, 'ServerAITurnStart', {})
    check_extractor(signals, memory_signals.round, { { 'Round', 'double', 19 } })
    check_extractor(
        signals,
        memory_signals.ownership,
        { { 'RegionID', 'int', 32 }, { 'FactionType', 'int', 2 } }
    )
    for _, name in ipairs({
        memory_signals.built,
        memory_signals.destroyed,
        memory_signals.captured,
        'ServerStrategicObjectsBuilt',
    }) do
        check_extractor(signals, name, {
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
local function check_probe(e)
    for name, value in pairs(e) do
        if
            type(value) == 'function'
            and (source or name ~= 'V2_TESTOriginalMain' and name ~= 'V2_BreadStock')
            and (name == 'Main' or name:match('^V2_TEST') or name:match('^V2_Bread'))
        then
            confirm(not debug.getupvalue(value, 1), name)
        end
    end
end
local function start_upkeep(options, e, subscriptions)
    e.PG.IsLoad = options.restore ~= nil
    options.upkeep(e)
    load(path .. 'MapScripts/V2_Upkeep.lua', e)
    for name, f in pairs(e) do
        if
            type(f) == 'function'
            and (name == 'Main' or name:match('^V2_') and (source or name ~= 'V2_StockMain'))
        then
            confirm(not debug.getupvalue(f, 1), name)
        end
    end
    if options.restore then
        e.V2_State = options.restore
        local m = e.TGWStrategicEventManager
        m.PlayerTurnActive = not options.enemyTurn
        m.IntroComplete, m.StartingTurn, m.TutorialActive = true, 18, false
        m.ConqueredRegions = options.history
        m.StoredPlayerEvents, m.StrategicEventsList = {}, {}
        -- Loaded games restore the subscriptions; registering again is a bug.
        for kind, signal in pairs({
            enemy = 'ServerAITurnStart',
            round = memory_signals.round,
            ownership = memory_signals.ownership,
        }) do
            subscriptions[kind] = { name = signal, handler = e.V2_Signal, params = { kind = kind } }
        end
    end
end
-- Start the complete Allied entry, not a second stock manager. Keep the
-- bare Bread replay in the isolated package; here the field book must arm too.
local function home_clock(e)
    local _, mailbox = dofile('tools/lua/test_settlement.lua')
    local box, live, resets = mailbox(), {}, 0
    local frames = e.PG_Import('Libs.FrameUpdate')
    frames.Register_Function = function(fn)
        live[fn] = true
    end
    frames.Unregister_Function = function(fn)
        live[fn] = nil
    end
    frames.Get_Registered_Funcs = function()
        return live
    end
    local function accept()
        return true
    end
    e.V2Engine = box.api
    box.api.Clear_Native_Recreate_Rules = accept
    box.api.Set_Native_Recreate_Rule = accept
    box.api.Set_Native_Recreate = function(allow)
        confirm(allow == true)
        resets = resets + 1
        return true
    end
    box.api.Log = accept
    e.Main()
    confirm(e.V2_ReturnFrame and live[e.V2_ReturnFrame] and not box.values['df.in'])
    e.V2_ReturnFrame()
    confirm(not live[e.V2_ReturnFrame] and resets >= 2)
    if e.PGGame.Get_Instance_Name() == 'CAMPAIGN_STRATEGIC_ALLIES_01' then
        confirm(resets == 2)
        confirm(e.V2_ReturnState and e.V2_ReturnState.ticket == box.values['df.in'])
    end
end
-- C2 and C3: replay the stock unpaused dispatch when private sources exist.
-- No timing, native fixups, GC or save/load ordering is simulated here.
local function return_clock(e, options, loaded)
    local frame = e.V2_TESTFrame
    local watch = options.link and options.link.recovery
    if not frame or not (options.reload or watch) then
        return e.Main
    end
    local frames = e.PG_Import('Libs.FrameUpdate')
    local live, fault = {}, options.frameFault
    local function tick()
        for fn in pairs(live) do
            fn(1)
        end
    end
    local paused = noop
    if source then
        local c = sandbox()
        for name, key in pairs({
            ['Libs.C.CPGGame'] = 'LuaUtils_Enable_Update_Callback',
            ['Utils.GameSignals'] = 'Handle_Pending_Signals',
            ['Libs.Timers'] = 'Timer_Update_Handler',
            ['Utils.PGRPC'] = 'Update_RPCs',
            ['Utils.TypeChecker'] = 'Register_Type_Validation',
            ['Utils.SaveLoad.Modules'] = 'Register_Saved_Module',
            ['Utils.SaveLoad.StringIDFunctions'] = 'Register_String_ID_Function',
        }) do
            c.PG_Require(name)[key] = noop
        end
        local store = c.PG_Require('Utils.UniqueGuard')
        store.Get_Stored_Value, store.Store_Value = noop, noop
        c.PG_Require('Libs.Timers').Get_CPU_Seconds = function()
            return 1
        end
        c.PG, c.PG_Print = { LuaState = 61 }, error
        local raw = load(source .. 'pglua/Libs/FrameUpdate.lua', c)
        for _, key in ipairs(raw[1]) do
            frames[key] = raw[key]
        end
        live, tick, paused =
            raw.Get_Registered_Funcs(), raw.Frame_Update_Handler, raw.Frame_Paused_Update_Handler
    else
        frames.Register_Function = function(fn)
            live[fn] = true
        end
        frames.Unregister_Function = function(fn)
            live[fn] = nil
        end
        frames.Get_Registered_Funcs = function()
            return live
        end
    end
    if watch and options.reload and options.saved.reading then
        frames.Register_Function(frame)
    end
    if fault == 'lost arm' then
        frames.Register_Function = noop
    end
    if fault == 'stale arm' then
        live[frame] = true
    end
    if fault == 'lost drop' then
        frames.Unregister_Function = noop
    end
    local link, replay = options.link, 0
    local function instrument()
        local probe = {}
        for field, fn in pairs(link) do
            probe[field] = fn
            if type(fn) == 'function' then
                probe[field] = function(...)
                    replay = replay + 1
                    return fn(...)
                end
            end
        end
        e.V2Engine = probe
    end
    return function()
        local saved = e.V2_TESTSave
        if not options.reload then
            e.Main()
            confirm(live[frame] and e.V2_TESTSave.reading == 0)
            return
        end
        instrument()
        if options.bread then
            confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
        e.Main()
        paused()
        confirm(not loaded['MapScripts.V2_TESTSettlement'] and saved == e.V2_TESTSave)
        if fault ~= 'lost arm' and fault ~= 'stale arm' then
            confirm(live[frame] and e.V2_TESTWaiting and replay == 0)
        end
        tick()
        confirm(not e.V2_TESTWaiting and replay > 0)
        confirm((not not live[frame]) == (watch or fault == 'lost drop' or fault == 'stale arm'))
        local calls, final = replay, e.V2_TESTSave
        tick()
        frame()
        confirm(replay == calls and e.V2_TESTSave == final)
        e.V2Engine = link
    end
end
local function trial(options)
    local host = sandbox()
    local e = restricted and restricted:new():get_sandbox_env()
        or {
            type = type,
            select = select,
            tostring = tostring,
            tonumber = tonumber,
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
        confirm(e.math.randomseed)
        e.math.randomseed = noop
    end
    local game = e.PG_Import('Libs.PGGame')
    game.Get_Instance_Name = function()
        return options.commission and 'CAMPAIGN_STRATEGIC_ALLIES_01' or 'V2_MEMORY_1916'
    end
    game.Get_Campaign_Game_Round = function()
        return round
    end
    game.Is_Object_In_State = no
    local misc = e.PG_Import('Design.Misc')
    misc.DialogBox_Display_Popup = function(id, text, handler)
        confirm(options.receipt and e.V2_State.receipt_attempted == true and e.V2_Busy)
        confirm(id == 'V2_front_memory_report' and handler == e.V2_DismissReceipt)
        confirm(not debug.getupvalue(handler, 1) and not debug.getupvalue(e.V2_ShowReceipt, 1))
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
        confirm(not subscriptions[params.kind] and not e.PG.IsLoad)
        confirm(debug.getupvalue(handler, 1) == nil)
        subscriptions[params.kind] = { name = name, handler = handler, params = params }
        return params.kind
    end
    e.Unregister_Global_Signal = function(handle)
        subscriptions[handle] = nil
    end
    local function record(action, region, id)
        confirm(action == 'add' or action == 'remove')
        confirm(
            id
                == (
                    options.commission and 'V2_Region_Effect_Depot_Constructing'
                    or 'V2_front_memory_BrokenApproaches'
                )
        )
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
            e.PGServer = e.PG_Import('Libs.PGServer')
            e.TGWStrategicEventManager = {
                CampaignInstances = { CAMPAIGN_STRATEGIC_ALLIES_01 = 3 },
                StrategicEventsShared = dofile('tools/lua/test_luxury.lua').shared(),
                StrategicEventsFaction1 = { EVENT_OBJ_F1_210 = {}, EVENT_OBJ_F1_209 = {} },
                StrategicEventsFaction2 = { EVENT_OBJ_F2_210 = {} },
            }
            e.Main = function()
                stock_calls = stock_calls + 1
                if options.bread or options.upkeep then
                    local m = e.TGWStrategicEventManager
                    m.PlayerID, m.PlayerFaction, m.AIPlayer = 1, 'Faction1_Strategic', 2
                    m.ConqueredRegions = m.ConqueredRegions or {}
                    m.PlayerTurnActive, m.TutorialActive = m.PlayerTurnActive ~= false, false
                    m.StartingTurn, m.EventTurnTracker, m.StoredPlayerEvents =
                        m.StartingTurn or round, round, {}
                end
            end
            return true
        end
        if
            key == 'MapScripts.V2_TESTSettlement'
            or key == 'MapScripts.V2_TESTReturn'
            or key == 'MapScripts.V2_TESTCrossing'
            or key == 'MapScripts.V2_TESTWatch'
        then
            return load('tools/lua/' .. file:sub(12), e)
        end
        assert(campaign_script(file) or key:match('^V2%.'), 'unexpected campaign module')
        return load(path .. file, e)
    end
    local function carry_options(key, value)
        if options.roster and key == 'V2.Mechanics.carryData' then
            if source then
                confirm(
                    value.roster
                        and value.limit == 192
                        and value.ornes == (options.link.ornes == true)
                        and (value.turning == true) == (options.link.turning == true)
                        and value.recovery == (options.link.recovery == true)
                )
            else
                value.turning = options.link.turning
                value.ornes = options.link.ornes == true
                value.recovery = options.link.recovery == true
                value.roster, value.limit = true, 192
                if options.wound then
                    value.shift, value.nextY, value.northY = value.advance, value.awayY - value.advance, 12420
                end
            end
        end
        if options.wound and key == 'V2.Mechanics.carryData' then
            if source then
                confirm(
                    value.controlHP == 401.5
                        and value.restart == options.restart
                        and value.connected == options.link.connected
                        and value.held == (options.link.held == true)
                )
            else
                value.held = options.link.held == true
                value.controlHP, value.restart, value.connected = 401.5, options.restart, options.link.connected
            end
        end
    end
    function e.require(key)
        assert(
            not loaded[key]
                or key == 'MapScripts.V2_TESTWatch' and options.link and options.link.recovery
                or (
                    (e.PG.IsLoad or options.bread or options.commission or options.upkeep)
                    and key:match('^V2%.')
                ),
            key
        )
        loaded[key] = true
        local value = read_module(key)
        carry_options(key, value)
        if key == 'V2.Config' then
            confirm(
                value.effects == false
                    and value.enabled == (home or arg[3] == 'observer' or arg[3] == 'receipt')
            )
            confirm(value.receipt == (arg[3] == 'receipt'))
            value.receipt = options.receipt == true
            value.enabled = not options.off
        end
        return value
    end
    if options.upkeep then
        start_upkeep(options, e, subscriptions)
        if options.bread then
            confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
        e.Main()
        confirm(stock_calls == 1)
        return e, markers, subscriptions
    end
    if options.probe then
        e.PG.IsLoad, e.V2_TESTSave, e.V2Engine = options.reload, options.saved, options.link
        if options.bread then
            options.bread(e)
        end
        load(options.probe, e)
        check_probe(e)
        if home then
            home_clock(e)
        else
            return_clock(e, options, loaded)()
        end
        confirm(stock_calls == 1)
        return e, markers
    end
    local function main_script()
        if not options.commission then
            return 'V2_Campaign'
        end
        local server = e.PG_Import('Libs.PGServer')
        server.Add_Strategic_Region_Effect = function(region, id)
            return record('add', region, id)
        end
        server.Remove_Strategic_Region_Effect = function(region, id)
            return record('remove', region, id)
        end
        return 'V2_Commission'
    end
    load(path .. 'MapScripts/' .. main_script() .. '.lua', e)
    confirm(e.Misc == misc and e.PGGame == game) -- private validation relies on the stock imports
    local function runtime()
        if options.commission then
            confirm(e.V2_Runtime == nil)
            return e.V2_LoadRuntime()
        end
        return e.V2_Runtime
    end
    local rt = runtime()
    local function check_libraries()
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
        if options.commission then
            confirm(
                rt.apply == e.V2_Construction
                    and type(rt.apply) == 'function'
                    and not debug.getupvalue(rt.apply, 1)
            )
            confirm(not pcall(rt.apply, 'remove', 'STRATEGIC_REGION_34', 'unrelated'))
            confirm(#rt.modules[1].data.order == (source and 105 or 2))
        else
            confirm(not rt.apply)
        end
    end
    check_libraries()
    -- Synthetic effect trials supply a recording adapter *outside* the observer.
    local function start()
        if options.restore then
            e.PG.IsLoad = true
            e.V2_State = rt.util.copy(options.restore.state)
            for kind, name in pairs(options.restore.names) do
                subscriptions[kind] = { name = name, handler = e.V2_Signal, params = { kind = kind } }
            end
        end
        if options.bread then
            confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
        e.Main()
        rt = runtime()
        if options.writes and e.V2_State then
            rt.config.effects, rt.apply = true, record
        end
        confirm(
            stock_calls == 1 and e.TGWStrategicEventManager.CampaignInstances[game.Get_Instance_Name()] == 3
        )
        if source and not options.restore then
            assert(next(e.TGWStrategicEventManager.StrategicEventsList))
        end
    end
    start()
    if options.off or options.fail then
        confirm(not e.V2_State and not next(subscriptions))
        return
    end
    if options.reject_legacy then
        confirm(not e.V2_State and markers[#markers] == 'V2 memory disabled: initialization')
        subscriptions.destroyed.handler({}, subscriptions.destroyed.params)
        confirm(markers[#markers] == 'V2 memory disabled: initialization')
        return
    end
    local function check_subscriptions()
        local count = 0
        for _ in pairs(subscriptions) do
            count = count + 1
        end
        if options.commission then
            confirm(count == 3 and subscriptions.strategic_built.name == 'ServerStrategicObjectsBuilt')
            confirm(
                subscriptions.round.name == memory_signals.round
                    and subscriptions.ownership.name == memory_signals.ownership
            )
            return
        end
        for kind, name in pairs(memory_signals) do
            assert(subscriptions[kind].name == name, kind)
        end
        confirm(count == 9) -- no generic completion subscription
        for kind, name in pairs(stock_signals) do
            confirm(subscriptions[kind].name == name)
        end
    end
    check_subscriptions()
    local function send(kind, data)
        local sub = confirm(subscriptions[kind])
        sub.handler(data, sub.params)
        confirm(not options.commission or e.V2_Runtime == nil)
        confirm(markers[#markers] ~= 'V2 memory signal error' and markers[#markers] ~= 'V2 depot signal error')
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
            rt = runtime()
        end
        confirm(e.V2_State and e.V2_State ~= saved and e.V2_State.round == round)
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
local function bread_test()
    local liberation = dofile('tools/lua/test_liberation.lua')
    local luxury = dofile('tools/lua/test_luxury.lua')
    dofile('tools/lua/test_bread.lua')(trial, confirm, path, liberation, luxury)
end
local function campaign_test()
    if home then
        bread_test()
        return true
    end
    if not source or arg[3] == 'upkeep' then
        dofile('tools/lua/test_upkeep.lua')(trial, confirm, source)
        if source then
            return true
        end
    end
    if not source or arg[3] == 'commission' then
        dofile('tools/lua/test_commission.lua')(trial, confirm)
        if source then
            return true
        end
    end
    if not source or arg[3] == 'bread' then
        bread_test()
        if source then
            return true
        end
    end
end
local function report_test()
    if campaign_test() then
        return true
    end
    if
        source
        and arg[3] ~= 'c2'
        and arg[3] ~= 'recreate'
        and arg[3] ~= 'carry'
        and arg[3] ~= 'c1'
        and not second
    then
        return false
    end
    local revisit = (arg[3] == 'c1' or not source) and dofile('tools/lua/test_revisit.lua')
    local advance = (second or not source) and dofile('tools/lua/test_advance.lua')
    dofile('tools/lua/test_report.lua')(
        trial,
        confirm,
        path,
        source,
        host_fixture,
        support,
        revisit,
        advance,
        arg[3]
    )
    return source ~= nil
end
if report_test() then
    return
end
local function check_save_token()
    dofile('tools/lua/test_token.lua')(trial, confirm, source and path .. 'MapScripts/' or 'tools/lua/')
end
if arg[3] == 'token' or not source then
    check_save_token()
    if source then
        return
    end
end
-- Only positive cases require a complete callback set.
local function vm(options)
    local e, send, advance, reload, calls, markers, snapshot = trial(options)
    assert(e and send and advance and reload and calls and markers and snapshot, 'VM failed to start')
    return e, send, advance, reload, calls, markers, snapshot
end
local a, b, c = 'STRATEGIC_REGION_19', 'STRATEGIC_REGION_20', 'STRATEGIC_REGION_32'
local trench, bunker = 'FIRING_TRENCH_BASIC_01', 'TRENCH_RESERVE_BUNKER'
local function report(from, to, n, name)
    return { Source = from, Dest = to, Count = n, ObjectType = name or trench }
end
local function receipt_paths()
    do
        local e, send, tick, _, calls = vm({ receipt = true })
        e.V2_Runtime.modules[1].data.receipt = nil
        send('destroyed', report(a, b, 2))
        tick()
        confirm(#calls == 0 and e.V2_State.receipt_attempted == false)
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
        confirm(#calls == 0 and e.V2_State.receipt_attempted == false)
        local before = snapshot()
        tick()
        confirm(#calls == 1 and calls[1] == 'TEXT_V2_REPORT_' .. edge[3] and e.V2_State.receipt_attempted)
        reload()
        loss()
        tick()
        confirm(#calls == 1)
        local _, _, advance, _, restored = vm({ round = 8, receipt = true, restore = before })
        advance()
        confirm(#restored == 1 and restored[1] == calls[1])
        trial({ round = 8, restore = before, reject_legacy = true }) -- no cross-mode loads
        before.state.receipt_attempted = nil
        trial({ round = 8, receipt = true, restore = before, reject_legacy = true })
    end
end
receipt_paths()
local function registration_failures()
    do
        local e, send, tick, reload, calls, log = vm({ receipt = true, dialog_error = true })
        for i = 1, 2 do
            send('destroyed', report(a, b, 2))
            send('destroyed', report(c, a, 2)) -- first destination in stable order
            tick()
            confirm(e.V2_State.receipt_attempted and #calls == 1 and calls[1] == 'TEXT_V2_REPORT_32_19')
            if i == 1 then
                confirm(log[#log] == 'V2 memory ignored receipt r=5')
            end
            reload()
        end
    end
    trial({ off = true })
    -- Failure at any slot must roll back every earlier registration.
    for kind in pairs(memory_signals) do
        trial({ fail = kind })
    end
    for kind in pairs(stock_signals) do
        trial({ fail = kind })
    end
end
registration_failures()
local function stock_signals_only()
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
            confirm(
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
            confirm(log[#log] == 'V2 memory ignored success r=4')
        end
        send('added', card('Success', 3))
        confirm(log[#log] == 'V2 memory ignored added r=4')
        for _, kind in ipairs({ 'success', 'expired', 'failed' }) do
            send(kind, card('Invalid', 3))
            confirm(log[#log] == 'V2 memory ignored ' .. kind .. ' r=4')
        end
        -- Native round may move first. The observation must not advance memory.
        e.PGGame.Get_Campaign_Game_Round = function()
            return 5
        end
        send('added', card('None', 0))
        confirm(log[#log] == 'V2 memory stock added r=5 EVENT_CHOICE_F1_01 start=0 context=NONE')
        confirm(e.V2_State.round == 4)
        e.V2_Runtime.core.dispatch = dispatch
        tick()
        confirm(
            #calls == 0 and log[#log] == 'V2 memory candidate ' .. c .. ' confirmed=false from=' .. a .. ' r=5'
        )
        local _, emit, advance, _, restored_calls, lines = vm({ restore = saved })
        emit('expired', card('Expired', 4))
        confirm(lines[#lines] == 'V2 memory stock expired r=4 EVENT_CHOICE_F1_01 start=4 context=EXPIRED')
        advance()
        confirm(#restored_calls == 0 and lines[#lines] == log[#log])
        -- A persisted pre-trace VM still has the five original subscriptions.
        confirm(saved.state.version == 3)
        saved.state.version = 2
        trial({ restore = saved, reject_legacy = true })
        saved.state.version = 1
        for kind in pairs(stock_signals) do
            saved.names[kind] = nil
        end
        trial({ restore = saved, reject_legacy = true })
    end
end
stock_signals_only()
local function restore_policy()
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
        confirm(
            current ~= previous and current.config.enabled and not current.config.effects and not current.apply
        )
        confirm(
            current.modules[1].data.effect == 'V2_front_memory_BrokenApproaches'
                and current.modules[1].data.regions[a] == 19
        )
        local n = #log
        current.config.enabled = false
        send('destroyed', report(a, b, 2))
        confirm(#log == n and not next(e.V2_State.slots.front_memory.data))
        current.config.enabled, opts.off = true, true
        if options.bread then
            confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
        e.Main()
        confirm(not e.V2_State and not e.V2_Runtime.config.enabled)
        send('destroyed', report(a, b, 2))
        confirm(#log == n)
    end
end
restore_policy()
local function dispatch_boundaries()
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
            confirm(log[n + i] == 'fixture ignored ' .. kind .. ' r=4')
        end
        confirm(e.V2_State.round == 4 and not next(e.V2_State.slots.front_memory.data))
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
        confirm(nested == 1 and not e.V2_Busy)
        advance()
        confirm(not log[#log]:match('candidate'))
        rt.config.effects = true
        confirm(not pcall(rt.store.start, rt, 5, nil, false))
        send('destroyed', report(a, b, 2))
        advance()
        confirm(#calls == 0 and not next(e.V2_State.active))
    end
    do
        local e, send, tick = vm({ receipt = true })
        local rt, root = e.V2_Runtime, e.V2_State
        send('destroyed', report(a, c, 2))
        rt.core.dispatch(rt, root, { kind = 'ownership', round = 5, region = c })
        confirm(root.round == 4 and root.slots.front_memory.disabled)
        tick()
        confirm(not root.receipt_attempted)
    end
end
dispatch_boundaries()
local function unordered_ownership()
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
            confirm(
                log[#log] == 'V2 memory ignored destroyed r=-' and not e.V2_State.slots.front_memory.disabled
            )
        end
        local change = { RegionID = case == 'bad_id' and -1 or 32 }
        if case == 'no_data' then
            change = nil
        end
        local n = #log
        send('ownership', change)
        send('ownership', change)
        confirm(#log == n + 3 and log[n + 1] == 'V2 memory disabled front_memory confirmed=false')
        local r = ({ ahead = '5', behind = '3', bad_id = '4', no_data = '4' })[case] or '-'
        confirm(log[n + 2] == 'V2 memory ignored ownership r=' .. r and log[n + 3] == log[n + 2])
        confirm(e.V2_State.round == 4 and e.V2_State.slots.front_memory.disabled)
        e.PGGame.Get_Campaign_Game_Round = getter
        reload()
        tick()
        send('destroyed', report(a, c, 2))
        tick()
        confirm(
            #calls == 0 and e.V2_State.receipt_attempted == false and e.V2_State.slots.front_memory.disabled
        )
        send('added', { EventObjectType = 'EVENT_TEST', StartingTurn = 6, CompletionContext = 'None' })
        confirm(log[#log] == 'V2 memory stock added r=6 EVENT_TEST start=6 context=NONE')
    end
end
unordered_ownership()
local function unrelated_slot()
    do
        local e, send, tick, reload, calls = vm({ writes = true })
        send('destroyed', report(a, b, 2))
        tick()
        local rt = e.V2_Runtime
        -- An unrelated slot that does not subscribe to ownership must survive.
        rt.modules[2] = { rule = { id = 'other', events = {} } }
        e.V2_State.slots.other = { data = {} }
        send('ownership', {})
        confirm(e.V2_State.slots.front_memory.disabled and not e.V2_State.slots.other.disabled)
        rt.modules[2], e.V2_State.slots.other = nil, nil
        reload()
        tick()
        confirm(
            #calls == 2
                and calls[1] == 'add:' .. b
                and calls[2] == 'remove:' .. b
                and not next(e.V2_State.active)
        )
    end
end
unrelated_slot()
local function restore_state()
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
            confirm(restored.V2_Runtime ~= original.V2_Runtime and lines[#lines]:match('restore r=4'))
            confirm(restored.V2_State and restored.V2_State ~= saved.state)
            -- First restore must qualify without any new input. Second sees a duplicate.
            if attempt == 2 then
                emit('destroyed', report(a, b, 2))
            end
            tick()
            confirm(lines[#lines] == candidate and #calls == 0)
            reload()
            tick(5)
            tick()
            local count = 0
            for _, line in ipairs(lines) do
                if line == candidate then
                    count = count + 1
                end
            end
            confirm(count == 1 and #calls == 0)
        end
        local fresh, _, tick, _, _, lines = vm({})
        tick()
        confirm(not next(fresh.V2_State.slots.front_memory.data) and lines[#lines] ~= candidate)
    end
    do
        local e, send, advance, _, calls, log = vm({})
        for _, r in ipairs({ report(b, a, 2), report(a, b, 2), report(a, c, 2) }) do
            send('destroyed', r)
        end
        advance()
        confirm(#calls == 0 and not next(e.V2_State.active))
        confirm(log[#log - 1]:match('candidate ' .. a) and log[#log]:match('candidate ' .. b))
    end
end
restore_state()
local function report_counts()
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
        confirm(not next(e.V2_State.slots.front_memory.data))
        send('captured', report(a, b, 5, bunker))
        send('built', report(a, b, 10))
        send('destroyed', report(b, a, 1))
        reload()
        send('destroyed', report(b, a, 1))
        send('destroyed', report(b, a, 1, 'FIRING_TRENCH_BASIC_02'))
        advance()
        advance() -- auto-resolve without reports
        confirm(#calls == 0)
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
        confirm(#calls == 2 and calls[1] == 'add:' .. a and calls[2] == 'add:' .. b)
        confirm(e.V2_State.active[a].confirmed and not e.V2_State.active[c])
        send('destroyed', report(a, b, 3))
        advance()
        confirm(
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
        confirm(#calls == 4)
    end
end
report_counts()
local function write_failures()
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
        confirm(#calls == 1)
        if answer == false then
            confirm(not next(e.V2_State.active))
        else
            confirm(e.V2_State.active[c].confirmed == false)
            reload()
            advance()
            confirm(calls[2] == 'remove:' .. c and e.V2_State.active[c])
            opts.reply = nil
            advance()
            confirm(calls[3] == 'remove:' .. c and not next(e.V2_State.active))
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
        confirm(e.V2_State.slots.front_memory.disabled and rt.modules[1].data.regions[a] == 19)
        advance()
        reload()
        confirm(#calls == 2 and calls[2] == 'remove:' .. b and not next(e.V2_State.active))
    end
end
write_failures()
local function store_diagnostics()
    -- Direct callers should see Store diagnostics, not incidental nil-index errors.
    do
        local e = vm({})
        local rt, saved = e.V2_Runtime, e.V2_State
        local function refused(reason, change)
            local damaged = rt.util.copy(saved)
            change(damaged)
            local ok, message = pcall(rt.store.start, rt, saved.round, damaged, true)
            assert(not ok and string.find(message, reason, 1, true), reason)
        end
        for _, oversized in ipairs({ string.rep('x', 129), string.rep('x', 254), string.rep('é', 127) }) do
            refused('unsafe save string', function(s)
                s.slots.front_memory.data.field = { oversized }
            end)
            refused('unsafe save string', function(s)
                s.active[oversized] = {}
            end)
        end
        refused('invalid module slot', function(s)
            s.slots.front_memory = nil
        end)
        refused('invalid module slot', function(s)
            s.slots.front_memory = 7
        end)
        refused('invalid active table', function(s)
            s.active = nil
        end)
        refused('invalid active table', function(s)
            s.active = false
        end)
        refused('invalid active record', function(s)
            s.active[a] = true
        end)
        refused('unknown active owner', function(s)
            s.active[a] = { owner = 'unknown' }
        end)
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
        if options.bread then
            confirm(not e.V2_ZonedRegion and not e.V2_ZonedStockRegion)
        end
        e.Main()
        confirm(e.V2_State == nil)
    end
end
store_diagnostics()
-- Store and Core must guard every rule, even one that happily accepts malformed data.
do
    local e = vm({})
    local rt = e.V2_Runtime
    local rule = rt.modules[1].rule
    local long = string.rep('z', 254)
    rule.valid = function(state)
        state.bad = long
        return true
    end
    rule.id = long
    confirm(not pcall(rt.store.start, rt, 0))
    rule.id = 'probe'
    rule.events = { built = true }
    local function attempt(value)
        local root = rt.store.start(rt, 0)
        confirm(not root.slots.probe.data.bad)
        rule.step = function()
            return { field = value }, {}
        end
        rt.core.dispatch(rt, root, { kind = 'built', round = 0 })
        return root.slots.probe
    end
    confirm(attempt({ long }).disabled)
    confirm(attempt({ [long] = true }).disabled)
    local row = string.rep('a', 128)
    local valid = attempt({ row })
    confirm(not valid.disabled and valid.data.field[1] == row and not valid.data.bad)
end
print('Front memory: offline reducer, callback and plain-state checks only')
