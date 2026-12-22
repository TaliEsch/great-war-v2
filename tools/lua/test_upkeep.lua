-- Run the actual campaign entry through two player wallets. In a private replay
-- the shipped Lua subtract wrapper, signal extractors and strategic AI are real;
-- object references, clocks, timers and everything below Lua are test doubles.
local function extract(path, start)
    local handle = assert(io.open(path, 'rb'))
    local text = handle:read('*a')
    handle:close()
    return assert(text:match(start .. '.-\nend')), text
end
local function native(source, subtract)
    if not source then
        return function(target, n)
            subtract(target, -n)
        end
    end
    local code = extract(
        source .. 'pglua/Libs/InstanceServer/ServerPlayers.lua',
        'local function modify_player_currency%b()'
    )
    local env = {
        PG_Verify_PG_Type = function(_, key)
            return key == 'CObjectRef'
        end,
        PG_Get_CObject = function(ref)
            return ref
        end,
        pgmc_serverplayers = { LuaAPI_Subtract_Player_Currency = subtract },
    }
    return setfenv(assert(loadstring(code .. '\nreturn modify_player_currency')), env)()
end
local function gates(source, confirm, rule, cfg)
    local convert, settings
    if source then
        local code, text = extract(
            source .. 'lua/AI/TGWStrategicAI.lua',
            'function TGWStrategicAI:ConvertCurrencyToSupply%b()'
        )
        ---@type table<string, any>
        local ai = { Print = function() end }
        for field, expected in pairs({
            Gold_ConvertAbundantSupplyTotal = 10000,
            Supply_DesiredMinimumBalance = 1500,
            Supply_DesiredMaximumBalance = 3000,
            StrategicGoldToSupplyConversionAmount = 500,
            Gold_OpportunityAssaultMinimum = 3000,
            Supply_PlannedAssaultMinimum = 500,
            Supply_OpportunityAssaultMinimum = 1000,
            Gold_BuildPrimaryStructureMinimum = 1000,
            Gold_BuildSecondaryStructureMinimum = 1500,
            Gold_BuildUpgradedStructureMinimum = 3000,
            Gold_CorpsPurchaseMinimum = 1500,
        }) do
            ai[field] = tonumber((text:match('%s' .. field .. '%s*=%s*(%d+),')))
            confirm(ai[field] == expected, field)
        end
        local calls = 0
        local api = {
            AIUtilStrategic_Get_Strategic_Resource_To_Supply_Conversion_Rate = function()
                return 0.8
            end,
            AIUtilStrategic_Convert_Resources_To_Supply = function(n)
                confirm(n == 500)
                calls = calls + 1
                return true
            end,
        }
        setfenv(assert(loadstring(code)), { TGWStrategicAI = ai, PGAI = api, math = math })()
        convert = function(s, g)
            ai.StrategicSupplyBalance, ai.StrategicGoldBalance = s, g
            calls = 0
            ai:ConvertCurrencyToSupply()
            return calls .. ':' .. ai.StrategicGoldBalance
        end
        settings = ai
    end
    for _, s in ipairs({
        0,
        99,
        100,
        101,
        499,
        500,
        501,
        999,
        1000,
        1001,
        1499,
        1500,
        1501,
        1619,
        1620,
        1627,
        1628,
        1635,
        1636,
        2000,
        2999,
        3000,
        3001,
        3120,
        3127,
        3128,
        3135,
        3136,
    }) do
        for _, g in ipairs({ 0, 500, 501, 999, 1000, 1499, 1500, 2999, 3000, 6000, 10000, 10001 }) do
            for _, bill in ipairs({ 120, 128, 136 }) do
                local available = rule.affordable(cfg, s, g, bill)
                confirm(available == math.min(bill, math.max(0, s - (g > 10000 and 3000 or 1500))))
                -- A shortfall stops the cycle; neither buyer pays a partial bill.
                local left = available == bill and s - bill or s
                confirm(
                    (left >= 100) == (s >= 100) and (left > 500) == (s > 500) and (left >= 1000) == (s >= 1000)
                )
                if convert then
                    confirm(convert(s, g) == convert(left, g))
                end
            end
        end
    end
    if settings then
        confirm(convert(1880, 6000) == '0:6000' and settings.StrategicSupplyBalance == 1880)
    end
end
local function census(game, fixture, fault, confirm)
    local names, owners = {}, {}
    local function map_objects(set)
        if fault == 'environment' or fault == 'mixed' then
            for i in ipairs(fixture.towns) do
                owners[i + 100] = 4
            end
            if fault == 'mixed' then
                owners[101] = tonumber(fixture.opening:sub(1, 1))
            end
        end
        for name in pairs(fixture.spacers) do
            local id = 900 + #set
            names[id], owners[id] = name, fault == 'held' and 2 or 4
            set[#set + 1] = id
        end
        if fault == 'gap' then
            set[#set] = nil
        end
    end
    game.Create_ObjectSet = function()
        return {}
    end
    game.Collect_Objects_By_Classification = function(set, kind)
        confirm(kind == 'StrategicRegion')
        for i, town in ipairs(fixture.towns) do
            local id = i + 100
            names[id] = 'Strategic_Region_' .. town
            owners[id] = tonumber(fixture.opening:sub(i, i))
            set[i] = id
        end
        if fault == 'missing' then
            set[#set] = nil
        end
        if fault == 'duplicate' then
            set[#set + 1] = 101
        end
        if fault == 'stranger' then
            owners[101] = 3
        end
        if fault == 'front' then
            owners[101] = 3 - owners[101]
        end
        if fault == 'ambiguous' then
            names[101] = names[102]
        end
        if fault == 'extra' then
            names[101] = 'Strategic_Region_900'
        end
        map_objects(set)
    end
    game.Get_Environment_Player = function()
        return 4
    end
    game.Get_Object_Type_Name = function(id)
        if fault == 'unnamed' then
            return nil
        end
        return names[id]
    end
    game.Get_Object_Owner_Player = function(id)
        return owners[id]
    end
    game.ObjectSet_Values = function(set)
        local index = 0
        return function()
            index = index + 1
            return set[index]
        end
    end
    game.Is_Object_Valid = function(id)
        return type(id) == 'number'
    end
    game.Get_Object_ID = function(id)
        if fault == 'sentinel' then
            return 32767
        end
        return id
    end
end
-- Fifteen front towns each. Town 20 relieves 1; 85 brings three German rear towns onto the line.
local function synthetic(cfg)
    cfg.towns, cfg.neighbours, cfg.opening = {}, {}, ''
    for n = 1, 15 do
        local peer = n + 19
        cfg.towns[2 * n - 1], cfg.towns[2 * n] = n, peer
        cfg.neighbours[n], cfg.neighbours[peer] = { peer }, { n }
        cfg.opening = cfg.opening .. '12'
    end
    local function join(a, b)
        table.insert(cfg.neighbours[a], b)
        table.insert(cfg.neighbours[b], a)
    end
    local function add(n)
        cfg.towns[#cfg.towns + 1] = n
        cfg.neighbours[n] = {}
        cfg.opening = cfg.opening .. '2'
    end
    -- Replace the 15-34 pair, keeping the Allied town exposed after taking 85.
    cfg.neighbours[15], cfg.neighbours[34] = {}, {}
    join(15, 33)
    add(85)
    join(15, 85)
    join(85, 34)
    for _, rear in ipairs({ 48, 49 }) do
        add(rear)
        join(85, rear)
    end
    add(45)
    join(20, 45)
    join(20, 21)
    join(32, 33)
    join(13, 33)
end
-- Verify both attack estimates against the actual resulting lines, not just
-- equal totals. The private replay calls stock's ownership handler directly.
local function territory(e, cfg, rule, source, confirm)
    local manager = e.TGWStrategicEventManager
    local function campaign(town, allies, central)
        local changes, stock = {}, {}
        local function read()
            return rule.front(cfg, changes, stock)
        end
        local function change(faction)
            rule.transfer(cfg, changes, town, faction)
            confirm(not pcall(read))
            if source then
                local receiver = {
                    PlayerFaction = 'Faction1_Strategic',
                    ConqueredRegions = stock,
                    BelgianRegions = {},
                    PlayerActionEventsTriggered = {},
                    StartStrategicEvent = function(_, name)
                        confirm(name == (faction == 0 and 'EVENT_PLAYER_19' or 'EVENT_PLAYER_20'))
                    end,
                }
                manager.OnRegionOwnershipChanged(
                    { RegionID = town, FactionType = faction },
                    { self = receiver }
                )
            else
                stock[town] = faction == 0
            end
            confirm(not pcall(rule.transfer, cfg, changes, town, faction))
        end
        local opening = read()
        local a, b, allied, german = rule.bills(cfg, opening, town)
        confirm(opening == cfg.opening and a == allies and b == central)
        rule.forecast(cfg, opening)
        change(0)
        local after = read()
        local c, d, first, second = rule.bills(cfg, after)
        confirm(after ~= opening and c == a and d == b and allied == first and german == second)
        if town == 20 or town == 85 then
            local own, their, target = rule.price(cfg, after)
            confirm(own == allies and their == central and target == town)
        else
            confirm(not pcall(rule.price, cfg, after))
        end
        confirm(not pcall(rule.forecast, cfg, after))
        confirm(not pcall(rule.bills, cfg, after, town))
        change(1)
        confirm(read() == opening and changes[town] == false and stock[town] == false)
        confirm(not pcall(rule.front, cfg, changes, {}) and not pcall(rule.front, cfg, {}, stock))
        confirm(not pcall(rule.front, cfg, { [town] = 1 }, { [town] = 1 }))
        confirm(not pcall(rule.transfer, cfg, {}, town, 2))
    end
    campaign(20, 120, 120)
    campaign(32, 128, source and 136 or 112)
    campaign(85, 128, 136)
    if source then
        campaign(38, 120, 120)
        campaign(39, 128, 128)
    end
    confirm(not pcall(rule.transfer, cfg, {}, 999, 0))
    confirm(not pcall(rule.front, cfg, { [999] = true }, { [999] = true }))
end
local function bind(e, f, source, confirm)
    local g, s = e.PG_Import('Libs.PGGame'), e.PG_Import('Libs.PGServer')
    g.Get_Instance_Name = function()
        return 'CAMPAIGN_STRATEGIC_ALLIES_01'
    end
    g.Get_Campaign_Game_Round = function()
        return f.round
    end
    g.Get_Campaign_Date_Year = function()
        return 1916
    end
    g.Get_Campaign_Date_Month = function()
        return f.round - 13
    end
    g.Is_Player_Human = e.Is_Player_Human
    g.Get_Player_Faction = function(id)
        return id == 1 and 'Faction1_Strategic' or 'Faction2_Strategic'
    end
    g.Get_Player_Currency = function(id)
        return f.banks[id]
    end
    g.Get_Player_Strategic_Currency = function(id)
        return f.gold[id]
    end
    local old = e.require
    e.require = function(key)
        local data = old(key)
        if key == 'V2.Mechanics.upkeepData' and not source then
            synthetic(data)
        end
        return data
    end
    census(g, e.require('V2.Mechanics.upkeepData'), f.fault, confirm)
    s.Server_Register_Strategic_Event_Popped_Up = function(cb)
        confirm(not e.PG.IsLoad)
        f.shown = cb
        return true
    end
    s.Server_Register_Strategic_Event_Closed = function(cb)
        confirm(not e.PG.IsLoad)
        f.closed = cb
        return true
    end
    e.Create_Timer = function()
        return 29
    end
    e.Start_Timer = function(timer, repeating, seconds, callback)
        confirm(timer == 29 and not repeating and seconds == 2)
        f.fire = callback
    end
    e.Start_Strategic_Event = function(key)
        f.dialogs[#f.dialogs + 1] = key
        if key ~= 'EVENT_V2_UPKEEP_STOP' then
            if f.fault ~= 'unseen' then
                f.shown(key)
            end
            if f.fault == 'double' then
                f.shown(key)
            end
            if f.fault ~= 'hidden' then
                f.closed(key)
            end
            if f.fault == 'reclosed' then
                f.closed(key)
            end
        end
        return true
    end
end
local function payment(e, f, source, confirm)
    local server = e.PG_Import('Libs.PGServer')
    server.Modify_Player_Currency = native(source, function(id, amount)
        local price = f.stock[85] and (id == 2 and 136 or 128) or 120
        confirm(amount == price and id == (#f.writes % 2 == 0 and 2 or 1))
        local root = e.V2_State
        f.attempt = e.V2_LoadRuntime().util.copy(root)
        confirm(root.slots.upkeep.data.stage == (id == 2 and 'central' or 'allies'))
        table.insert(f.writes, id)
        if f.fault == 'silent' then
            return
        end
        f.banks[id] = f.banks[id] - amount
        if f.fault == 'other' then
            f.banks[3 - id] = f.banks[3 - id] - 1
        end
        if f.fault == 'raised' then
            error('unknown result')
        end
        if f.fault == 'gold' then
            f.gold[id] = f.gold[id] - 1
        end
        f.signal('enemy')
        f.signal('round')
    end)
end
return function(trial, confirm, source)
    local function start(f, saved)
        local function setup(e)
            bind(e, f, source, confirm)
            payment(e, f, source, confirm)
        end
        local e, marks, subs = trial({
            upkeep = setup,
            restore = saved,
            history = f.stock,
            enemyTurn = f.enemyTurn,
            round = f.round,
            fail = f.fault == 'subscribe' and 'round' or nil,
        })
        local manager = e.TGWStrategicEventManager
        if not source then
            manager.StartStrategicEvent = function(self, name)
                confirm(self == manager and self.PlayerTurnActive)
                e.Start_Strategic_Event(name)
            end
        end
        if f.fault == 'subscribe' then
            confirm(not next(subs) and not e.V2_State)
            return e, marks
        end
        confirm(
            subs.enemy.name == 'ServerAITurnStart' and subs.round.name == 'ServerStrategicGameRoundAdvanced'
        )
        confirm(subs.ownership.name == 'ServerStrategicRegionOwnershipChanged')
        manager.StartingTurn = 18
        manager.IntroComplete = true
        f.stock = manager.ConqueredRegions
        if saved then
            f.shown, f.closed = e.V2_Shown, e.V2_Report
        end
        f.signal = function(kind, payload)
            if kind == 'round' and f.round >= 19 then
                manager.PlayerTurnActive = true
            end
            local hook = subs[kind]
            hook.handler(payload or (kind == 'enemy' and {} or { Round = f.round }), hook.params)
        end
        if not saved then
            f.closed('EVENT_CAMPAIGN_INTRO_F1_1916')
            f.closed('EVENT_SYS_INCREASE_RESEARCH_GRANT')
            confirm(#f.writes == 0 and f.fire)
            f.fire()
            f.fire()
        end
        return e, marks
    end
    local function funds(fault)
        return {
            banks = { 2000, 2000 },
            gold = { 6000, 6000 },
            writes = {},
            dialogs = {},
            round = 18,
            fault = fault,
        }
    end
    local function save(e)
        local rt = e.V2_LoadRuntime()
        return rt.util.copy(e.V2_State)
    end
    local function reload(f, e, stage)
        local saved = save(e)
        confirm(saved.slots.upkeep.data.stage == stage)
        local fresh = start(f, saved)
        if stage == 'settled' then
            confirm(fresh.V2_State and fresh.V2_State ~= saved)
        else
            confirm(not fresh.V2_State)
            f.fire()
            confirm(f.dialogs[#f.dialogs] == 'EVENT_V2_UPKEEP_STOP')
        end
    end
    local function changed_bill(f, e)
        local altered = save(e)
        local state = altered.slots.upkeep.data
        confirm(state.alliedLine ~= state.germanLine)
        state.germanLine = state.alliedLine
        local restored = start(f, altered)
        f.signal('enemy')
        confirm(not restored.V2_State and #f.writes == 0)
        f.fire()
        confirm(f.dialogs[2] == 'EVENT_V2_UPKEEP_STOP')
        f.fire = nil
        restored.Main()
        confirm(not f.fire and not restored.V2_State and #f.dialogs == 2)
    end
    local function cancellations()
        local f = funds()
        local e = start(f)
        changed_bill(f, e)
        f.enemyTurn = true
        local lost = start(f, save(e))
        confirm(not lost.V2_State)
        f.signal('enemy')
        confirm(#f.writes == 0)
        f = funds()
        e = start(f)
        f.signal('enemy')
        reload(f, e, 'paid')
        f.signal('enemy')
        f.round = 19
        f.signal('round')
        confirm(#f.writes == 1 and f.banks[1] == 2000)
    end
    cancellations()
    local function charge_enemy(f)
        f.signal('enemy')
        f.signal('enemy')
        confirm(#f.writes == 1 and f.writes[1] == 2 and f.banks[2] == 1880 and f.banks[1] == 2000)
        local interrupted = f.attempt
        local resume, shown, closed = f.signal, f.shown, f.closed
        local lost = start(f, interrupted)
        f.signal('enemy')
        confirm(not lost.V2_State and #f.writes == 1)
        f.signal, f.shown, f.closed = resume, shown, closed
    end
    local function once(defence)
        local f = funds()
        local e, marks = start(f)
        confirm(f.dialogs[1] == 'EVENT_V2_UPKEEP_QUOTE' and #f.dialogs == 1, table.concat(marks, ';'))
        local rt, cfg = e.V2_LoadRuntime()
        gates(source, confirm, rt.modules[1].rule, cfg)
        territory(e, cfg, rt.modules[1].rule, source, confirm)
        confirm(#cfg.towns == (source and 105 or 34))
        charge_enemy(f)
        f.round = 19
        if defence then
            f.banks = { 1900, 1680 }
        end
        f.signal('round')
        f.signal('round')
        f.fire()
        f.fire()
        confirm(#f.writes == 2 and f.writes[2] == 1 and f.banks[1] == (defence and 1780 or 1880))
        confirm(#f.dialogs == 2 and f.dialogs[2] == 'EVENT_V2_UPKEEP_JUNE')
        start(f, f.attempt)
        f.signal('round')
        confirm(start(f, save(e)).V2_State)
        f.signal('round')
        f.signal('round')
        confirm(#f.writes == 2 and #f.dialogs == 2)
    end
    once(false)
    once(true)
    local function later(f, e)
        f.round, f.fire = 21, nil
        local ended = start(f, save(e))
        f.signal('enemy')
        f.signal('round')
        confirm(not ended.V2_State and not f.fire and #f.writes == 4 and #f.dialogs == 3)
        f.round = 20
    end
    local function campaign(town, first)
        local f = funds('environment')
        local e = start(f)
        local function resume(stage)
            local saved = save(e)
            confirm(saved.slots.upkeep.data.stage == stage)
            e = start(f, saved)
            confirm(e.V2_State and e.V2_State ~= saved)
        end
        local function turn(round, taken, own, other)
            f.round = round
            resume('armed') -- strategic VM restored from the tactical save
            if taken then
                f.signal('ownership', { RegionID = town, FactionType = 0 })
                f.stock[town] = true
                resume('armed')
            end
            local count = #f.writes
            local one, two = f.banks[1], f.banks[2]
            f.signal('enemy')
            f.signal('enemy')
            confirm(
                #f.writes == count + 1 and f.banks[2] == two - other and f.banks[1] == one,
                'German payment'
            )
            f.round = round + 1
            f.signal('round')
            f.signal('round')
            confirm(#f.writes == count + 2 and f.banks[1] == one - own, 'Allied payment')
            f.fire()
            f.fire()
            confirm(#f.dialogs == round - 16 and e.V2_State, table.concat(f.dialogs, ','))
            local card = round == 18 and 'JUNE' or 'JULY'
            if next(f.stock) then
                card = card .. (town == 85 and '_LONGWY' or '_METZ')
            end
            confirm(f.dialogs[#f.dialogs] == 'EVENT_V2_UPKEEP_' .. card)
        end
        f.banks = { 2200, 1989 }
        local a, b = town == 85 and 128 or 120, town == 85 and 136 or 120
        local cost = first and a or 120
        turn(18, first, cost, first and b or 120)
        f.banks = { f.banks[1] + 200, f.banks[2] - 11 }
        f.gold = { 7500, 4500 }
        turn(19, not first and town ~= 0, a, b)
        resume('settled')
        f.signal('enemy')
        f.signal('round')
        local state = e.V2_State.slots.upkeep.data
        confirm(state.may.allies.left == 2200 - cost and state.allies.left == f.banks[1])
        confirm(state.central.left == f.banks[2] and #f.writes == 4 and #f.dialogs == 3)
        later(f, e)
        local altered = save(e)
        altered.slots.upkeep.data.may.central.left = 1
        confirm(not start(f, altered).V2_State)
        if town ~= 0 then
            f.stock = {}
            confirm(not start(f, save(e)).V2_State)
        end
    end
    campaign(85, false)
    campaign(85, true)
    campaign(20, false)
    campaign(0, false)
    local function broken(fault)
        local f = funds('environment')
        local e = start(f)
        local data = { RegionID = 85, FactionType = 0 }
        if fault == 'clock' then
            f.round = 19
        end
        if fault == 'region' then
            data.RegionID = 32
        end
        if fault == 'faction' then
            data.FactionType = 2
        end
        if fault == 'absent' then
            data.FactionType = nil
        end
        if fault == 'turn' then
            e.TGWStrategicEventManager.PlayerTurnActive = false
        end
        f.signal('ownership', data)
        if fault == 'repeat' then
            f.signal('ownership', data)
        end
        if fault ~= 'missed' then
            f.stock[data.RegionID] = fault ~= 'opposite'
        end
        if fault == 'short' then
            f.banks[2] = 1635
        end
        f.round = 18
        f.signal('enemy')
        f.round = 19
        f.signal('round')
        f.fire()
        confirm(not e.V2_State and #f.writes == 0 and f.dialogs[2] == 'EVENT_V2_UPKEEP_STOP', fault)
    end
    local failures = { 'absent', 'turn', 'clock', 'region', 'faction', 'repeat', 'missed', 'opposite', 'short' }
    for _, fault in ipairs(failures) do
        broken(fault)
    end

    local function invalidate(fault, f, e)
        if fault == 'reload' then
            f.stock[85] = true
            reload(f, e, 'armed')
        elseif fault == 'transfer' then
            f.signal('ownership')
            f.fire()
            confirm(f.dialogs[2] == 'EVENT_V2_UPKEEP_STOP')
        elseif fault == 'delta' then
            e.TGWStrategicEventManager.ConqueredRegions[32] = false
        elseif fault == 'purchase' then
            f.gold[2] = 10001
        end
    end
    local function initial(fault)
        local f = funds('environment')
        local e = start(f)
        confirm(#f.dialogs == 1 and e.V2_State)
        invalidate(fault, f, e)
        f.signal('enemy')
        if fault == 'paidReload' then
            f.enemyTurn, f.fire = true, nil
            local resumed = start(f, save(e))
            confirm(not resumed.V2_State and not f.fire and #f.dialogs == 1)
        elseif fault == 'late' then
            e.TGWStrategicEventManager.PlayerTurnActive = false
            f.signal('ownership')
            f.fire()
            confirm(#f.dialogs == 1)
        end
        f.signal('enemy')
        f.round = 19
        f.signal('round')
        f.signal('round')
        if fault ~= 'ok' then
            f.fire()
            confirm(f.dialogs[2] == 'EVENT_V2_UPKEEP_STOP' and #f.dialogs == 2, fault)
        end
        if fault == 'ok' then
            confirm(#f.writes == 2 and f.banks[1] == 1880 and f.banks[2] == 1880)
            reload(f, e, 'receipt')
            f.signal('round')
            confirm(#f.writes == 2)
        elseif fault == 'paidReload' or fault == 'late' then
            confirm(#f.writes == 1 and f.writes[1] == 2)
        else
            confirm(#f.writes == 0, fault)
        end
    end
    for _, fault in ipairs({ 'ok', 'reload', 'transfer', 'delta', 'paidReload', 'purchase', 'late' }) do
        initial(fault)
    end
    for _, fault in ipairs({
        'gap',
        'mixed',
        'held',
        'missing',
        'duplicate',
        'ambiguous',
        'unnamed',
        'stranger',
        'front',
        'extra',
        'sentinel',
        'hidden',
        'double',
        'reclosed',
        'unseen',
        'subscribe',
    }) do
        local f = funds(fault)
        start(f)
        if f.signal then
            f.signal('enemy')
            f.round = 19
            f.signal('round')
        end
        confirm(#f.writes == 0, fault)
        f.fire()
        confirm(f.dialogs[#f.dialogs] == 'EVENT_V2_UPKEEP_STOP', fault)
    end
    for _, fault in ipairs({ 'raised', 'silent', 'gold', 'other' }) do
        local f = funds(fault)
        start(f)
        f.signal('enemy')
        f.signal('enemy')
        f.round = 19
        f.signal('round')
        f.fire()
        confirm(#f.writes == 1 and f.dialogs[2] == 'EVENT_V2_UPKEEP_STOP', fault)
    end
    for _, id in ipairs({ 1, 2 }) do
        local f = funds()
        start(f)
        f.banks[id] = 999
        f.signal('enemy')
        f.round = 19
        f.signal('round')
        confirm(#f.writes == 0)
    end
end
