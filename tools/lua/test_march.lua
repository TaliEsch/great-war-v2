-- Exercise the two private wrappers, not an engine or a selector simulation.
local function enableStanding(box)
    function box.api.Clear_Native_Recreate_Rules()
        box.rules = {}
        return true
    end
    function box.api.Set_Native_Recreate_Rule(region, depth, side, leaf)
        assert(region == 32 and depth == 3 and side == 'ALLIED' and not leaf, 'wrong destination')
        box.rules[#box.rules + 1] = depth
        return true
    end
    function box.api.Set_Native_Recreate(allow)
        assert(allow == true, 'legacy request')
        return true
    end
    return box
end

local function initial(confirm, ctx, transport, visit, field, mode)
    local box = transport.mailbox()
    if mode == 'standing' then
        enableStanding(box)
    end
    local calls, resets = {}, 0
    function box.api.Set_Native_Recreate(allow, ...)
        if allow then
            resets = resets + 1
            if mode == 'reset' and resets > 2 then
                return nil, 'no engine'
            end
        end
        calls[#calls + 1] = { allow, ... }
        return true
    end
    box.api.Get_Native_Recreate_Suppressed = error
    local first, _, _, _, modules = ctx.campaign(ctx, box)
    confirm(first and modules == 'DF modules 28/28 ok', modules)
    confirm(not first.prior and #calls == 2 and calls[1][1] and calls[2][1])
    local function wire(packet)
        return transport.env.carry.encode(packet, first.ticket, field, transport.env.rt.util)
    end
    box.values = {
        ['df.field'] = '32:2:15:2',
        ['df.begin'] = wire(visit.pair.opening),
        ['df.end'] = wire(visit.pair.report),
    }
    box.returned = true
    return box, calls, first
end
local function expect(confirm, aim, nextLine)
    confirm(aim and #aim == 5 and aim[1] == false, nextLine)
    confirm(aim[2] == 32 and aim[3] == 3)
    confirm(aim[4] == 'ALLIED' and aim[5] == 3 and nextLine == 'DF request ALLIED 32 3 3 2')
end
local function request(confirm, ctx, transport, visit, field, mode)
    local box, calls, first = initial(confirm, ctx, transport, visit, field, mode)
    local saved, line, issue, nextLine = ctx.campaign(ctx, box, first, mode)
    if mode == 'reset' then
        confirm(not saved and issue and #calls == 2 and box.returned)
        return
    end
    confirm(saved and saved.prior and not box.returned, issue or line)
    expect(confirm, calls[6], nextLine)
    if mode == 'log' then
        confirm(issue and #calls == 7 and calls[7][1])
    else
        confirm(not issue and #calls == 6)
    end
    return box.values
end

local function reload(confirm, ctx, transport, saved)
    local cold = enableStanding(transport.mailbox())
    local loaded, phase, issue = ctx.campaign(ctx, cold, saved)
    confirm(not issue and phase:match('^DF campaign load '), issue or phase)
    confirm(loaded.version == 3 and loaded.ticket ~= saved.ticket and #cold.rules == 1)
    confirm(cold.values['df.in'] == loaded.ticket and cold.values['df.g.32.2']:find(loaded.ticket, 1, true))
    for _, fault in ipairs({ 'stale', 'drop', 'lost', 'wrong', 'failed' }) do
        local broken = enableStanding(transport.mailbox())
        local kept, _, problem = ctx.campaign(ctx, broken, loaded, fault)
        confirm(problem and kept == loaded and not broken.values['df.in'] and not next(broken.rules), fault)
    end
    local short = enableStanding(transport.mailbox())
    short.drop = 'df.g'
    local newer, _, problem = ctx.campaign(ctx, short, loaded)
    confirm(problem and newer.version == 3 and newer.ticket ~= loaded.ticket and newer.book.fields['32:2'])
    confirm(not next(short.rules) and not short.values['df.in'])
end
local function standing(confirm, ctx, transport, visit, field)
    local box, calls, first = initial(confirm, ctx, transport, visit, field, 'standing')
    confirm(first.version == 3 and not next(first.book.fields) and not next(box.rules))
    local saved, _, why, _, _, trace = ctx.campaign(ctx, box, first)
    local log = table.concat(trace, ';')
    confirm(not why and log:find('DF campaign return ', 1, true) and not box.returned, why or log)
    confirm(saved.version == 3 and saved.book.fields['32:2'].count == 6, log)
    confirm(log:find('Ground omit 9 B wreck', 1, true) and log:find('Ground omit 7 M emplacement', 1, true))
    confirm(#calls == 4 and #box.rules == 1 and box.values['df.g.32.2'])
    reload(confirm, ctx, transport, saved)
end

local function signals(env, h)
    local selected = {}
    h.signals, h.sent = selected, 0
    env.Register_Global_Signal = function(k, f)
        assert(not selected[k], 'unexpected deployment callback')
        selected[k] = f
        return true
    end
    env.ServerTacticalStrategicScriptEvent_Handler = function(data, ...)
        h.sent = h.sent + 1
        return 'stock', data, nil, ...
    end
    env.Misc = {
        ListBoxText_Set_Text = function(box, row, text, hidden)
            assert(box == 'designerTextListBox' and hidden == false, 'unexpected deployment callback')
            if row == 'designerTextListBoxrow1' then
                h.heading = text
            else
                assert(row == 'designerTextListBoxrow2', 'wrong order row')
                h.text = text
            end
        end,
        ListBoxText_Set_Hidden = function(group, flag)
            assert(group == 'designerTextGroup' and type(flag) == 'boolean', 'unexpected deployment callback')
            assert(
                flag
                    or (h.heading == (h.expected or 'Attacking Ornes') and h.text == 'Orders')
                    or (not h.heading and h.text == 'Checked'),
                'order shown before its heading'
            )
            h.visible = not flag
        end,
        GiveTacticalSupply = function(player, delta)
            assert(player == h.sides() and delta == -1, 'unexpected deployment callback')
            h.paid = (h.paid or 0) + 1
        end,
    }
    env.Phase01_ObjectiveObjects =
        { Bonus_01 = { Obj = 'designerTextListBoxrow1' }, Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
end

-- TEST camera notes only. Distance is from the checked Allied HQ. Use the
-- current work's own position, not an assumed grid or an old object ID.
local function mapPoint(field, x, y)
    local u, v = (1 + x / field.width) / 2, (1 - y / field.height) / 2
    assert(u >= 0 and u <= 1 and v >= 0 and v <= 1, 'outside map')
    return string.format(
        '%.4f,%.4f @%d,%d',
        u,
        v,
        1081 + math.floor(176 * u + 0.5),
        29 + math.floor(200 * v + 0.5)
    )
end
local function hints(log, field, works)
    local list = {}
    for id, w in pairs(works) do
        local dx, dy = w.x - field.homeX, w.rawY - field.homeY
        list[#list + 1] = { id = id, distance = dx * dx + dy * dy, x = w.x, y = w.rawY }
    end
    table.sort(list, function(a, b)
        return a.distance < b.distance or a.distance == b.distance and a.id < b.id
    end)
    if #list == 0 then
        log('March map none eligible')
    end
    for i, w in ipairs(list) do
        local here = mapPoint(field, w.x, w.y)
        local back = mapPoint(field, w.x, w.y + field.shift)
        local rank = i == 1 and 'pick' or tostring(i)
        assert(
            log('March map ' .. rank .. ' id=' .. w.id .. ' here=' .. here .. ' back=' .. back) == true,
            'missing hint'
        )
    end
end
local function withMap(turn, log, field)
    local function open(enabled, host, seat, ...)
        local driver = turn.open(enabled, host, seat, ...)
        if driver and seat.side == 'F1' and not pcall(hints, log, field, seat.works) then
            pcall(log, 'March map unavailable: invalid coordinates or missing log')
        end
        return driver
    end
    return { open = open }
end
local function camera(confirm, env, field)
    local lines = {}
    local turn = withMap(env.turn, env.log, field)
    local function guide(works)
        local seat = { side = 'F1', works = works }
        local driver = turn.open(true, {}, seat, env.carry, env.orderRuntime)
        confirm(driver and type(driver.select) == 'function' and seat.works == works)
    end
    local on = true
    local function log(line)
        lines[#lines + 1] = line
        return on
    end
    return function()
        local a, b = { x = 4820, rawY = -9980 }, { x = 3380, rawY = -9180 }
        guide({ [13] = b, [12] = a, [11] = a })
        confirm(lines[1]:match('^March map pick id=11 ') and lines[2]:match('^March map 2 id=12 '))
        confirm(
            lines[3]:match('^March map 3 id=13 here=0%.6237,0%.7957 @1191,188 back=0%.6237,0%.0741 @1191,44$'),
            lines[3]
        )
        confirm(a.x == 4820 and b.rawY == -9180 and not b.distance)
        guide({})
        confirm(lines[4] == 'March map none eligible')
        on = false
        guide({ [9] = b })
        confirm(lines[6]:match('^March map unavailable:'))
    end,
        log
end

local function order(confirm, open, values, opened, mode)
    local count, replies, closed = 0, 0, 0
    local driver, nested = {}, error
    local function fake(enabled, env, h, offer, side)
        assert(
            enabled and h.guard() and side == 'ALLIED' and offer.field.depth == 2,
            'unexpected deployment callback'
        )
        assert(
            offer.target.depth == 3 and env.orderRuntime.modules[1].data.card == 'V2_REVERSE_PARAPET',
            'unexpected deployment callback'
        )
        local verify, sink = camera(confirm, env, offer.target)
        local previous = h.link.Log
        h.link.Log = function(_, line)
            return sink(line)
        end
        verify()
        h.link.Log = previous
        assert(h.notice('Orders') and not pcall(h.debit, h.sides(), 2), 'unexpected deployment callback')
        driver.guard = h.guard
        if mode == 'refused' then
            return nil, 'landing refused'
        elseif mode == 'raised' then
            error('landing error')
        end
        h.debit(h.sides(), 1)
        if mode == 'nested' then
            nested({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' })
        end
        return driver
    end
    function driver.tick()
        assert(driver.guard(), 'unexpected deployment callback')
        count = count + 1
    end
    function driver.close()
        assert(not driver.guard(), 'unexpected deployment callback')
        closed = closed + 1
    end
    function driver.answer()
        replies = replies + 1
    end
    function driver.selection(data, flag)
        assert(data == 'work' and type(flag) == 'boolean', 'unexpected deployment callback')
        replies = replies + 1
    end
    local function bind(env, h)
        nested = function(data)
            return env.GamePhaseStarted_Handler(data)
        end
        signals(env, h)
        h.facts.previous = 3
        for key, value in pairs(values) do
            h.values[key] = value
        end
    end
    local env, h = open(32, 3, nil, bind, { open = fake })
    local function phase(name)
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name })
    end
    phase('PRE_BATTLE')
    env.SetObjectiveText()
    for _ = 1, 11 do
        env.CTrenchPauseTimer()
    end
    confirm(
        h.text == 'Orders' and h.visible == (mode == nil) and (h.paid or 0) == opened,
        table.concat(h.messages, ';')
    )
    local function respond()
        h.signals.ObjectSelected('work')
        h.signals.ObjectUnselected('work')
        local a, b, c, d = env.ServerTacticalStrategicScriptEvent_Handler('card', 'arg')
        confirm(a == 'stock' and b == 'card' and not c and d == 'arg')
    end
    respond()
    phase('BATTLE')
    respond()
    env.CTrenchPauseTimer()
    confirm(h.sent == 2 and closed == opened and not driver.guard() and h.visible == false)
    if mode then
        confirm(replies == 0 and count == 0)
    else
        confirm(replies == 3 and count == 1)
    end
    if mode ~= 'nested' then
        confirm(h.final)
        h.final()
        confirm(h.values['df.field'] == '32:3:18:3')
    end
end

local function checkSeed(confirm, seen, unclaimed, fault, trace)
    confirm(
        table.concat(seen, ',')
            == (
                unclaimed and 'stock,TrenchTemplates.FAR_20x25_MAP_04_NOMANS_NORTH,other'
                or 'line,TURRET_FORT_CANNON_ALLIES,other'
            ),
        trace
    )
    if fault == 'gun' then
        confirm(trace:find('stop reason=placement need=TURRET_FORT_CANNON_ALLIES got=refused row=2', 1, true))
    end
end

-- A German human can defend an Allied advance and vice versa. The role is
-- a stock fact, not a property of the leaf or the campaign the human chose.
local function roles(confirm, open, exercise, region, defending, fault)
    local function bind(env, h)
        signals(env, h)
        local a, b = h.sides()
        if defending then
            env.MapData.SideAInfo.PlayerRef, env.MapData.SideBInfo.PlayerRef = b, a
            function env.Is_Player_Human(p)
                return p == b
            end
        end
        function env.Get_Is_Human_Attacker()
            if fault ~= 'missing' then
                return not defending
            end
        end
        h.expected = (defending and 'Defending ' or 'Attacking ') .. (region == 32 and 'Bezonvaux' or 'Ornes')
        h.values['df.g'] = 'index'
        h.link.Get_Native_Recreate_Suppressed = function()
            return true, region, 2, region == 32 and 'ALLIED' or 'GERMAN'
        end
    end
    local calls, active, scope = 0, nil, nil
    local function deploy(_, _, h, offer, seat)
        local human = h.sides()
        local allied = (region == 32) ~= defending
        assert(offer.standing and seat == (allied and 'ALLIED' or 'GERMAN'), 'wrong role')
        assert(h.human(human) and h.guard() and h.notice('Orders'), 'wrong command')
        calls, active = calls + 1, h.guard
        h.started = true -- As after an accepted placement: no relief retry.
        local role = scope.Get_Is_Human_Attacker
        scope.Get_Is_Human_Attacker = function()
            return defending
        end
        assert(not active(), 'changed attack direction')
        scope.Get_Is_Human_Attacker = role
        return { close = function() end, tick = error }
    end
    local env, h = open(region, 2, nil, bind, { open = deploy })
    scope = env
    exercise(confirm, env, h)
    local log = table.concat(h.messages, ';')
    if fault then
        confirm(not h.final and calls == 0 and log:find('unknown role', 1, true), log)
        return
    end
    confirm(calls == 1 and h.heading == h.expected and not active() and h.visible == false, log)
    assert(h.final, log)()
    confirm(h.values['df.field'] == region .. ':2:18:1', log)
end

-- P218b: the stock fort occupied 517 during fill, before the +10 survey.
local function fill(confirm, open, values, fault)
    local leaf = 'FAR_20X25_MAP_02_000_ALLIED_1918'
    local data = 'TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_01'
    local seen, ticks, started = {}, 0, 0
    local function spawn(_, name, amount, saved)
        assert(amount == -1 and saved, 'unexpected seed')
        seen[#seen + 1] = name == data and 'stock' or name
    end
    local function bind(env, h)
        signals(env, h)
        for k, v in pairs(values) do
            h.values[k] = v
        end
        h.facts.instance, h.facts.age, h.facts.previous = leaf, 20, 2
        h.link.Get_Native_Recreate_Suppressed = function()
            return true, 32, 1, 'ALLIED', 2, fault == 'foreign' and 'OTHER' or leaf
        end
        h.template = {
            { ObjectType = 'FIRING_TRENCH_BASIC_03' },
            { ObjectType = 'TURRET_FORT_CANNON_ALLIES', Position = { X = 1, Y = 2 }, Facing = 3 },
        }
        env.PGServer.Request_Create_Structure = function(player, name, x, y, a, b, c)
            assert(player == h.sides() and x == 1 and y == 2 and a == 3 and not b and c, 'unexpected placement')
            seen[#seen + 1] = name
            if fault == 'during' and name == 'line' then
                error('uncertain handle')
            end
            if fault == 'gun' and name ~= 'line' then
                return nil
            end
            return {}
        end
        env.SpawnPlayerAssetsCount = spawn
        env.FillTrenchDataByInstance = function()
            env.SpawnPlayerAssetsCount(h.sides(), data, -1, true)
            env.SpawnPlayerAssetsCount(h.sides(), 'TrenchTemplates.FAR_20x25_MAP_04_NOMANS_NORTH', -1, true)
            env.SpawnPlayerAssetsCount(h.sides(), 'other', -1, true)
            if fault == 'stock' then
                error('stock error')
            end
        end
    end
    local function deploy(_, _, host)
        started = started + 1
        if fault == 'before' then
            error('no placement')
        end
        assert(host.guard() and host.notice('wait'), 'no custody')
        host.place(host.sides(), 'line', 1, 2, 3, false, true)
        return {
            tick = function()
                assert(host.guard() and host.notice('Checked'), 'audit custody')
                ticks = ticks + 1
            end,
            close = function() end,
        }
    end
    local env, h = open(32, 1, nil, bind, { open = deploy })
    local ok = pcall(env.FillTrenchDataByInstance)
    confirm(ok == (fault ~= 'stock') and env.SpawnPlayerAssetsCount == spawn and not h.text)
    local unclaimed = fault == 'before' or fault == 'foreign'
    if not unclaimed then
        env.FillTrenchDataByInstance()
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    env.SetObjectiveText()
    for _ = 1, 12 do
        env.CTrenchPauseTimer()
    end
    checkSeed(confirm, seen, unclaimed, fault, table.concat(h.messages, ';'))
    confirm(started == (fault == 'foreign' and 0 or 1))
    confirm(ticks == ((unclaimed or fault == 'during') and 0 or 12))
    confirm(ticks == 0 or (h.text == 'Checked' and h.visible and not h.heading))
end

-- A live suppression without a readable report must first let stock run.
-- The timer may inspect the field only once, never after an uncertain write.
local function ladder(confirm, open, fault, expected)
    local steps = {}
    local function add(which)
        steps[#steps + 1] = which
    end
    local function bind(env, h)
        signals(env, h)
        local leaf = 'FAR_20X25_MAP_02_000_ALLIED_1918'
        h.facts.instance, h.facts.age, h.facts.previous = leaf, 20, 2
        if fault ~= 'missing' then
            h.values['df.g'] = 'index'
        end
        h.link.Get_Native_Recreate_Suppressed = function()
            return fault ~= 'hold', 32, 1, 'ALLIED', nil, leaf
        end
        env.SpawnPlayerAssetsCount = function(_, _, amount, saved)
            confirm(amount == -1 and saved)
            add('stock')
        end
        env.PGServer.Request_Create_Structure = function()
            add('write')
            error('unknown result')
        end
        env.FillTrenchDataByInstance = function()
            env.SpawnPlayerAssetsCount(h.sides(), 'TrenchTemplates.FAR_20x25_MAP_04_NOMANS_NORTH', -1, true)
            assert(fault ~= 'failed', 'stock failed')
        end
    end
    local function attempt(_, _, host, offer)
        assert(offer.standing and host.guard(), 'lost standing offer')
        add(offer.relief and 'relief' or 'record')
        if fault == 'uncertain' then
            host.place()
        end
        return nil, 'refused'
    end
    local env, h = open(32, 1, nil, bind, { open = attempt })
    confirm(pcall(env.FillTrenchDataByInstance) == (fault ~= 'failed'))
    if fault ~= 'hold' then
        env.FillTrenchDataByInstance()
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    env.SetObjectiveText()
    for _ = 1, 13 do
        env.CTrenchPauseTimer()
    end
    confirm(
        table.concat(steps, ',') == expected,
        table.concat(steps, ',') .. ':' .. table.concat(h.messages, ';')
    )
end

-- A missed early fill still permits one standing attempt. Neither a changed
-- offer nor a failed fallback lookup may cost the next closing report.
local function lateOffer(confirm, open, exercise, lost)
    local attempted = 0
    local function bind(env, h)
        signals(env, h)
        local leaf = 'FAR_20X25_MAP_02_000_ALLIED_1918'
        h.facts.instance, h.facts.age, h.facts.previous = leaf, 20, 2
        if lost then
            local count = 0
            env.Get_Instance_Name = function()
                count = count + 1
                assert(count ~= 2, 'lost lookup')
                return leaf
            end
        else
            h.values['df.g'] = 'index'
        end
        h.link.Get_Native_Recreate_Suppressed = function()
            return true, 32, 1, 'ALLIED', nil, leaf
        end
    end
    local function attempt(_, _, host, offer)
        assert(not host.entry and offer.standing and not offer.relief, 'unexpected timer offer')
        attempted = attempted + 1
        offer.target.region = 19
        error('changed offer')
    end
    local env, h = open(32, 1, nil, bind, { open = attempt })
    exercise(confirm, env, h)
    local trace = table.concat(h.messages, ';')
    assert(h.final, trace)()
    confirm(attempted == (lost and 0 or 1) and h.values['df.field'] == '32:1:20:2', trace)
    confirm(trace:find(lost and 'lost lookup' or 'changed offer', 1, true), trace)
end

return function(confirm, host, source, dir, transport, open, campaign, exercise, push, fixture, returning)
    lateOffer(confirm, open, exercise, false)
    lateOffer(confirm, open, exercise, true)
    ladder(confirm, open, 'unreadable', 'record,stock,relief')
    ladder(confirm, open, 'missing', 'stock,relief')
    ladder(confirm, open, 'hold', 'stock')
    ladder(confirm, open, 'failed', 'record,stock')
    ladder(confirm, open, 'uncertain', 'record,write')
    for _, fault in ipairs({ 'clear', 'foreign', 'before', 'during', 'stock', 'gun' }) do
        fill(confirm, open, returning, fault)
    end
    local base = 'tools/lua/return/'
    local ctx = {
        campaign = campaign,
        confirm = confirm,
        host = host,
        source = source,
        dir = dir,
        march = base,
        entry = base .. 'V2_MarchLaunch.lua',
    }
    for fault, expected in pairs({
        alias = '27/28 wrong history',
        failed = '27/28 wrong parapet',
        ['modules log'] = '28/28 ok',
    }) do
        local box = transport.mailbox()
        box.api.Set_Native_Recreate = function(allow)
            confirm(allow == true)
            return true
        end
        local saved, line, reason, orderLine, modules = campaign(ctx, box, nil, fault)
        confirm(modules == 'DF modules ' .. expected and not saved and not line and reason and not orderLine)
        confirm(not box.values['df.in'])
    end
    for _, region in ipairs({ 32, 19 }) do
        roles(confirm, open, exercise, region, true)
        roles(confirm, open, exercise, region, false)
        roles(confirm, open, exercise, region, false, 'missing')
    end
    local _, visit, field = push(fixture, source, 32)
    standing(confirm, ctx, transport, visit, field)
    ctx.german = true
    standing(confirm, ctx, transport, visit, field)
    ctx.german = nil
    local values = request(confirm, ctx, transport, visit, field)
    request(confirm, ctx, transport, visit, field, 'reset')
    request(confirm, ctx, transport, visit, field, 'log')
    for _, late in ipairs({ true, false }) do
        local env, h = open(32, 1, nil, signals, { open = error })
        h.facts.age, h.facts.previous = 20, 2
        if late then
            h.facts.instance = 'FAR_20X25_MAP_02_000_ALLIED_1918'
        end
        exercise(confirm, env, h)
        if late then
            assert(h.final, table.concat(h.messages, ';'))()
            confirm(h.values['df.field'] == '32:1:20:2')
        else
            confirm(not h.final and not h.values['df.field'])
        end
    end
    local env, h = open(32, 1, nil, signals, { open = error })
    confirm(env.FillTrenchDataByInstance() == 'fallback')
    exercise(confirm, env, h)
    assert(h.final, table.concat(h.messages, ';'))()
    confirm(h.messages[1] == 'DF modules 28/28 ok', h.messages[1])
    confirm(h.values['df.field'] == '32:1:18:1' and not next(h.signals))
    order(confirm, open, values, 1)
    order(confirm, open, values, 1, 'nested')
    order(confirm, open, values, 0, 'refused')
    order(confirm, open, values, 0, 'raised')
end
