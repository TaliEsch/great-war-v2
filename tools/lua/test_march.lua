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
    confirm(first and modules == 'DF modules 31/31 ok', modules)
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
        ListBoxText_Set_Text = function(box, row, text, translate)
            assert(
                box == 'designerTextListBox' and translate == (text == h.textId),
                'unexpected deployment callback'
            )
            if h.textId and row == 'designerTextListBoxrow1' then
                assert(translate and text == h.textId, 'expected translated heading')
                text = h.expected
            end
            if row == 'designerTextListBoxrow1' then
                h.heading = text
            else
                assert(row == 'designerTextListBoxrow2', 'wrong order row')
                h.text = text
            end
        end,
        ListBoxText_Set_Hidden = function(group, flag)
            assert(group == 'designerTextGroup' and type(flag) == 'boolean', 'unexpected deployment callback')
            local expectedText = h.stock or (h.checked and 'Checked' or 'Orders')
            assert(
                flag
                    or (h.heading == (h.expected or 'Attacking Ornes') and h.text == expectedText)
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

-- Exercise the old hint inputs through the actual player binding. No
-- minimap projection, new order handle, or dependence on a camera logger.
local function unwrapped(confirm, env, h)
    local lines = {}
    local previous = h.link.Log
    local on = true
    h.link.Log = function(_, line)
        lines[#lines + 1] = line
        return on
    end
    local function guide(works)
        local seat = { side = 'F1', works = works }
        local driver = env.turn.open(true, {}, seat, env.carry, env.orderRuntime)
        confirm(driver and type(driver.select) == 'function' and seat.works == works)
        confirm(#lines == 0, table.concat(lines, ';'))
    end
    local a, b = { x = 4820, rawY = -9980 }, { x = 3380, rawY = -9180 }
    guide({ [13] = b, [12] = a, [11] = a })
    confirm(a.x == 4820 and b.rawY == -9180 and not b.distance)
    guide({})
    on = false
    guide({ [9] = b })
    h.link.Log = previous
end

local function order(confirm, open, values, opened, mode)
    local count, replies, closed = 0, 0, 0
    local driver, nested = {}, error
    local turn, openTurn
    local function fake(enabled, env, h, offer, side)
        assert(
            enabled and h.guard() and side == 'ALLIED' and offer.field.depth == 2,
            'unexpected deployment callback'
        )
        assert(
            offer.target.depth == 3 and env.orderRuntime.modules[1].data.card == 'V2_REVERSE_PARAPET',
            'unexpected deployment callback'
        )
        confirm(turn == env.turn and openTurn == env.turn.open)
        unwrapped(confirm, env, h)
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
        local load = env.require
        env.require = function(name)
            local rule = load(name)
            if name == 'V2.Turn' then
                turn, openTurn = rule, rule.open
            end
            return rule
        end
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
    confirm(not table.concat(h.messages, ';'):find('March map', 1, true))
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

local function checkSeed(confirm, seen, unclaimed, fault, trace, gun)
    confirm(
        table.concat(seen, ',')
            == (
                unclaimed and 'stock,TrenchTemplates.FAR_20x25_MAP_04_NOMANS_NORTH,other'
                or 'line,' .. gun .. ',other'
            ),
        trace
    )
    if fault == 'gun' then
        confirm(trace:find('stop reason=placement need=' .. gun .. ' got=refused row=2', 1, true))
    end
end

local function checkApproach(confirm, env, h, region)
    local parents = {
        [16] = 'FAR_20X22_MAP_03_000_GERMAN_1916',
        [20] = 'FAR_20X25_MAP_06_000_ALLIED_1916',
        [23] = 'FAR_20X25_MAP_03_V1_000_GERMAN_1916',
        [33] = 'FAR_22X25_MAP_01_000_ALLIED_1916',
        [40] = 'FAR_20X25_MAP_01_000_ALLIED_1916',
    }
    local key = env.Get_Instance_Name()
    confirm(env.FillTrenchDataByInstance() == 'base:' .. parents[region])
    confirm(env.InstanceInfo.GetTxtTagInstance(key) == 'title:' .. parents[region])
    local clean = key:gsub('1916$', '1914')
    local late = key:gsub('1916$', '1918')
    confirm(env.InstanceInfo.GetBaseInstance(clean) == 'base:' .. parents[region]:gsub('_1916$', ''))
    confirm(env.InstanceInfo.GetTxtTagInstance(late) == 'title:' .. parents[region]:gsub('1916$', '1918'))
    confirm(env.InstanceInfo.GetTxtTagInstance('other') == 'title:other')
    confirm(
        h.original.GetBaseInstance(key) == 'base:' .. key
            and h.original.GetTxtTagInstance(key) == 'title:' .. key
    )
end

local function originalLookup(env, h)
    h.original = {
        GetBaseInstance = function(key)
            return 'base:' .. key
        end,
        GetTxtTagInstance = function(key)
            return 'title:' .. key
        end,
    }
    env.InstanceInfo = h.original
    env.FillTrenchDataByInstance = function()
        return env.InstanceInfo.GetBaseInstance(env.Get_Instance_Name())
    end
end

-- P229a reached the right part of Metz without ever seeing Vionville.
local function expectedTitle(h, region, depth, title, defending)
    if title then
        h.expected = (defending and 'Defending ' or 'Attacking ') .. title
        if title:find('[^ -~]') then
            local role = defending and 'DEFEND' or 'ATTACK'
            h.textId = string.format('TEXT_V2_FIELD_%s_%d_%d', role, region, depth)
        end
    end
end

-- Native placement needs a heading, not the March order handlers or a new objective.
local function nativeTitle(confirm, open, exercise, configure, region, depth, title, defending, fault)
    local function bind(env, h)
        signals(env, h)
        if region == 16 then
            originalLookup(env, h)
        end
        h.stock, h.text = 'Capture objectives', 'Capture objectives'
        expectedTitle(h, region, depth, title, defending)
        h.values['df.g'] = 'index'
        if defending then
            local a, b = h.sides()
            env.MapData.SideAInfo.PlayerRef, env.MapData.SideBInfo.PlayerRef = b, a
            env.Is_Player_Human = function(p)
                return p == b
            end
            env.Get_Is_Human_Attacker = function()
                return false
            end
        end
        if fault == 'row' then
            env.Phase01_ObjectiveObjects.Bonus_02.Obj = 'other'
        end
        h.link.Get_Native_Recreate_Suppressed = function()
            if fault ~= 'missing' then
                return false
            end
        end
    end
    local env, h = open(region, depth, nil, bind, { open = error, configure = configure })
    exercise(confirm, env, h)
    local log = table.concat(h.messages, ';')
    if title and not fault then
        confirm(h.heading == h.expected and h.visible == false and log:find('DF native field ', 1, true), log)
    else
        confirm(not h.heading and h.visible == nil, log)
    end
    confirm(env.Phase01_ObjectiveObjects.Bonus_01.Obj == 'designerTextListBoxrow1', log)
    confirm(h.text == h.stock and not h.signals.ObjectSelected and not h.signals.ObjectUnselected, log)
    assert(h.final, log)()
    confirm(h.values['df.field'] == region .. ':' .. depth .. ':18:1', log)
end

-- A German human can defend an Allied advance and vice versa. The role is
-- a stock fact, not a property of the leaf or the campaign the human chose.
local function roles(confirm, open, exercise, region, defending, fault, level, configure)
    local depth = level or 2
    local alliedAttack = ({
        [20] = true,
        [21] = true,
        [32] = true,
        [33] = true,
        [40] = true,
        [43] = true,
        [38] = true,
        [61] = true,
        [62] = true,
        [100] = true,
        [29] = true,
        [39] = true,
        [153] = true,
        [154] = true,
        [85] = true,
    })[region] == true
    local reversed = fault == 'retaken'
    alliedAttack = alliedAttack ~= reversed
    local titles = { [2] = region == 32 and 'Bezonvaux' or 'Ornes' }
    if level then
        titles = ({
            [14] = { 'Sainte-Menehould: Cheppy', 'Sainte-Menehould: Vauquois' },
            [16] = {
                'Château-Thierry',
                'Château-Thierry: Monthiers',
                'Château-Thierry: Givry',
                'Château-Thierry: Belleau',
            },
            [19] = {
                'Verdun: Ville-dvt-Chaumont',
                'Verdun: Bois des Caures',
                'Verdun: Beaumont',
                'Verdun: Louvemont',
            },
            [20] = {
                'Metz',
                'Metz: Vionville',
                'Metz: Rezonville',
                'Metz: Gravelotte',
            },
            [23] = {
                'Soissons',
                'Soissons: Pargny',
                'Soissons: Chemin des Dames',
                'Soissons: Aizy-Jouy',
            },
            [24] = { 'Compiègne: Dives', 'Compiègne: Thiescourt', 'Compiègne: Ridge 171' },
            [32] = {
                [2] = 'Thionville: Bezonvaux',
                [3] = 'Thionville: Ornes',
                [4] = 'Thionville: Grémilly',
            },
            [33] = {
                'Stenay',
                'Stenay: Chassogne',
                'Stenay: Villers-devant-Dun',
                'Stenay: Bois de Tailly',
            },
            [37] = {
                'Villers-Bretonneux: Sart',
                'Villers-Bretonneux: Bayonv.',
                'Villers-Bretonneux: Lamotte',
            },
            [40] = {
                'Péronne',
                'Péronne: Hardécourt',
                'Péronne: Maurepas',
                'Péronne: Combles',
            },
            [15] = { 'Châtillon-sur-Marne: Signal', 'Châtillon-sur-Marne: Hollow' },
            [21] = { 'Vouziers: Marvaux', 'Vouziers: Monthois' },
            [41] = { 'Arras: Vimy Ridge', 'Arras: Béthune road' },
            [43] = { 'Lille: Fauquissart', 'Lille: Fromelles' },
            [104] = { 'Châlons-sur-Marne: Hurlus', 'Châlons-sur-Marne: Roman Rd' },
            [38] = { 'Noyon: Pimprez', 'Noyon: Ourscamps' },
            [61] = { 'Ghent: Aarsele', 'Ghent: Vinkt' },
            [62] = { 'Rethel: Bergnicourt', 'Rethel: Garenne Saint-Loup' },
            [88] = { 'Bar-le-Duc: Belrain', 'Bar-le-Duc: Rumont' },
            [100] = { 'Morhange: Burlioncourt', 'Morhange: Petite Seille' },
            [39] = { 'Laon: Lierval', 'Laon: Nouvion' },
            [29] = { 'Saint-Avold: Créhange', 'Saint-Avold: Faulquemont' },
            [134] = { 'Montmirail: Artonges', 'Montmirail: Rouge Fossé' },
            [153] = { 'Strasbourg: Balbronn', 'Strasbourg: Scharrachberg' },
            [154] = { 'Freiburg: Hardtle', 'Freiburg: Tuniberg' },
            [57] = { 'Hazebrouck: Wulvergem', 'Hazebrouck: Kemmelberg', 'Hazebrouck: Loker' },
            [85] = { 'Longwy: Beuveille', 'Longwy: La Caure' },
            [91] = {
                'Meaux: Trocy-en-Multien',
                'Meaux: Étrépilly',
                'Meaux: Barcy-Chambry',
            },
            [105] = { 'Labuissière: Loos', 'Labuissière: Crassier' },
        })[region]
    end
    local approach = level == 1
        and ({ [16] = true, [20] = true, [23] = true, [33] = true, [40] = true })[region]
    local attacking = not defending
    local function bind(env, h)
        signals(env, h)
        local a, b = h.sides()
        if defending ~= reversed then
            env.MapData.SideAInfo.PlayerRef, env.MapData.SideBInfo.PlayerRef = b, a
            function env.Is_Player_Human(p)
                return p == b
            end
        end
        function env.Get_Is_Human_Attacker()
            if fault ~= 'missing' then
                return attacking
            end
        end
        if approach then
            originalLookup(env, h)
        end
        expectedTitle(h, region, depth, titles[depth], defending)
        h.values['df.g'] = 'index'
        h.link.Get_Native_Recreate_Suppressed = function()
            return true, region, depth, alliedAttack and 'ALLIED' or 'GERMAN'
        end
    end
    local calls, active = 0, nil
    local function deploy(_, _, h, offer, seat)
        local human = h.sides()
        local allied = alliedAttack ~= defending
        assert((offer.target.holder ~= nil) == reversed, 'wrong regional control')
        assert(offer.standing and seat == (allied and 'ALLIED' or 'GERMAN'), 'wrong role')
        assert(h.human(human) and h.guard() and h.notice('Orders'), 'wrong command')
        calls, active = calls + 1, h.guard
        h.started = true -- As after an accepted placement: no relief retry.
        attacking = defending
        assert(not active(), 'changed attack direction')
        attacking = not defending
        return { close = function() end, tick = error }
    end
    local env, h = open(region, depth, nil, bind, { open = deploy, configure = configure })
    if approach then
        checkApproach(confirm, env, h, region)
    elseif level then
        env.FillTrenchDataByInstance()
        confirm(env.MapData.InstanceName == h.facts.instance:lower())
        local prefix = 'TrenchTemplates.' .. h.facts.instance .. '_TMP_'
        confirm(
            env.MapData.TrenchDataNorth == prefix .. 'NORTH_000'
                and env.MapData.TrenchDataSouth == prefix .. 'SOUTH_000'
        )
    end
    exercise(confirm, env, h)
    local log = table.concat(h.messages, ';')
    if fault == 'missing' then
        confirm(not h.final and calls == 0 and log:find('unknown role', 1, true), log)
        return
    end
    confirm(calls == 1 and h.heading == h.expected and not assert(active, log)() and h.visible == false, log)
    assert(h.final, log)()
    confirm(h.values['df.field'] == region .. ':' .. depth .. ':18:1', log)
end

local function checkFill(confirm, env, h, fault, configure, seen, gun, counts)
    local refused = ({ wrong = true, foreign = true })[fault]
    local unclaimed = fault == 'before' or refused
    if not unclaimed then
        env.FillTrenchDataByInstance()
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    env.SetObjectiveText()
    for _ = 1, 12 do
        env.CTrenchPauseTimer()
    end
    checkSeed(confirm, seen, unclaimed, fault, table.concat(h.messages, ';'), gun)
    local started, ticks = counts()
    confirm(started == (refused and 0 or 1), fault .. ':' .. started .. ':' .. table.concat(h.messages, ';'))
    confirm(ticks == ((unclaimed or fault == 'during') and 0 or 12))
    confirm(
        ticks == 0
            or (
                h.text == 'Checked'
                and h.visible
                and (configure and h.heading == h.expected or not configure and not h.heading)
            )
    )
end

-- P218b: the stock fort occupied 517 during fill, before the +10 survey.
local function fill(confirm, open, values, fault, configure, dated, retaken)
    local alias = configure and not dated
    local leaf = 'FAR_20X25_MAP_02_000_ALLIED_1918'
    local data = 'TrenchTemplates.FAR_20x25_MAP_02_TMP_FORT_A_01'
    if alias then
        leaf = 'V2_METZ_D0_APPROACH_1918'
        data = 'TrenchTemplates.FAR_20x25_MAP_06_TMP_FORT_02'
    end
    local gun = alias and 'TURRET_FORT_MACHINE_GUN_GERMAN' or 'TURRET_FORT_CANNON_ALLIES'
    local seen, ticks, started = {}, 0, 0
    local function spawn(_, name, amount, saved)
        assert(amount == -1 and saved, 'unexpected seed')
        seen[#seen + 1] = name == data and 'stock' or name
    end
    local function bind(env, h)
        signals(env, h)
        -- Same human and fort on the same bank, but after a change of control
        -- the human now defends it against a German counterattack.
        local german = (retaken == true) ~= (fault == 'wrong')
        function env.Get_Is_Human_Attacker()
            return not retaken
        end
        if alias then
            h.expected, h.checked = retaken and 'Defending Metz' or 'Attacking Metz', true
        end
        for k, v in pairs(values) do
            h.values[k] = v
        end
        h.facts.instance, h.facts.age, h.facts.previous = leaf, 20, 2
        h.link.Get_Native_Recreate_Suppressed = function()
            if alias then
                return true, 20, 1, german and 'GERMAN' or 'ALLIED', 2, fault == 'foreign' and leaf or nil
            end
            ---@type string?
            local name = fault == 'foreign' and 'OTHER' or leaf
            if dated == 'replaced' and fault ~= 'foreign' then
                name = nil
            end
            return true, 32, 1, german and 'GERMAN' or 'ALLIED', 2, name
        end
        h.template = {
            { ObjectType = 'FIRING_TRENCH_BASIC_03' },
            { ObjectType = gun, Position = { X = 1, Y = 2 }, Facing = 3 },
        }
        env.PGServer.Request_Create_Structure = function(player, name, x, y, a, b, c)
            local home, away = h.sides()
            local expected = alias and name ~= 'line' and away or home
            assert(player == expected and x == 1 and y == 2 and a == 3 and not b and c, 'unexpected placement')
            seen[#seen + 1] = name
            if fault == 'during' and name == 'line' then
                error('uncertain handle')
            end
            if fault == 'gun' and name ~= 'line' then
                return nil
            end
            return {}
        end
        if alias then
            env.InstanceInfo = {
                GetBaseInstance = function(key)
                    return key
                end,
                GetTxtTagInstance = error,
            }
        end
        env.SpawnPlayerAssetsCount = spawn
        env.FillTrenchDataByInstance = function()
            if alias then
                assert(
                    env.InstanceInfo.GetBaseInstance(env.Get_Instance_Name())
                        == 'FAR_20X25_MAP_06_000_ALLIED_1918',
                    'wrong Metz parent'
                )
            end
            local home, away = h.sides()
            env.SpawnPlayerAssetsCount(alias and away or home, data, -1, true)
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
    local env, h = open(alias and 20 or 32, 1, nil, bind, { open = deploy, configure = configure })
    local ok = pcall(env.FillTrenchDataByInstance)
    confirm(ok == (fault ~= 'stock') and env.SpawnPlayerAssetsCount == spawn and not h.text)
    checkFill(confirm, env, h, fault, alias, seen, gun, function()
        return started, ticks
    end)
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

local function regionalRoles(confirm, open, exercise, fixture, source)
    local _, _, _, lib = fixture.mechanic('depth', source)
    local configure = lib('Mechanics/V2_CampaignFields')
    for _, fault in ipairs({ 'clear', 'foreign', 'wrong', 'during', 'gun' }) do
        local index = { ['df.g'] = 'index' }
        fill(confirm, open, index, fault, configure)
        fill(confirm, open, index, fault, configure, 'native')
        fill(confirm, open, index, fault, configure, 'replaced')
        fill(confirm, open, index, fault, configure, nil, true)
        fill(confirm, open, index, fault, configure, 'native', true)
        fill(confirm, open, index, fault, configure, 'replaced', true)
    end
    for _, defending in ipairs({ false, true }) do
        nativeTitle(confirm, open, exercise, configure, 16, 1, 'Château-Thierry', defending)
        nativeTitle(confirm, open, exercise, configure, 20, 2, 'Metz: Vionville', defending)
        nativeTitle(confirm, open, exercise, configure, 57, 1, 'Hazebrouck: Wulvergem', defending)
        nativeTitle(confirm, open, exercise, configure, 85, 1, 'Longwy: Beuveille', defending)
        nativeTitle(confirm, open, exercise, configure, 15, 2, 'Châtillon-sur-Marne: Hollow', defending)
        nativeTitle(confirm, open, exercise, configure, 41, 1, 'Arras: Vimy Ridge', defending)
        nativeTitle(confirm, open, exercise, configure, 41, 2, 'Arras: Béthune road', defending)
        nativeTitle(confirm, open, exercise, configure, 104, 2, 'Châlons-sur-Marne: Roman Rd', defending)
        nativeTitle(confirm, open, exercise, configure, 38, 2, 'Noyon: Ourscamps', defending)
        nativeTitle(confirm, open, exercise, configure, 61, 2, 'Ghent: Vinkt', defending)
        nativeTitle(confirm, open, exercise, configure, 62, 2, 'Rethel: Garenne Saint-Loup', defending)
        nativeTitle(confirm, open, exercise, configure, 88, 2, 'Bar-le-Duc: Rumont', defending)
        nativeTitle(confirm, open, exercise, configure, 100, 2, 'Morhange: Petite Seille', defending)
        nativeTitle(confirm, open, exercise, configure, 39, 2, 'Laon: Nouvion', defending)
        nativeTitle(confirm, open, exercise, configure, 29, 2, 'Saint-Avold: Faulquemont', defending)
        nativeTitle(confirm, open, exercise, configure, 134, 2, 'Montmirail: Rouge Fossé', defending)
        nativeTitle(confirm, open, exercise, configure, 153, 2, 'Strasbourg: Scharrachberg', defending)
        nativeTitle(confirm, open, exercise, configure, 154, 2, 'Freiburg: Tuniberg', defending)
        nativeTitle(confirm, open, exercise, configure, 32, 1, nil, defending)
    end
    for _, fault in ipairs({ 'row', 'missing' }) do
        nativeTitle(confirm, open, exercise, configure, 20, 2, 'Metz: Vionville', false, fault)
    end
    local data = configure(lib('Mechanics/depthData'))
    local lookup = lib('Mechanics/depth').field
    confirm(lookup(data, 20, 1) and not lookup(data, 91, 4))
    local levels = { [19] = { 1, 2, 3, 4 }, [20] = { 1, 2, 3, 4 }, [91] = { 1, 2, 3 } }
    for _, region in ipairs({ 24, 37, 57 }) do
        confirm(lookup(data, region, 3) and not lookup(data, region, 4))
        levels[region] = { 1, 2, 3 }
    end
    for _, region in ipairs({ 14, 15, 21, 29, 38, 39, 41, 43, 61, 62, 85, 88, 100, 104, 105, 134, 153, 154 }) do
        confirm(lookup(data, region, 2) and not lookup(data, region, 3))
        levels[region] = { 1, 2 }
    end
    levels[32] = { 2, 3, 4 }
    for _, region in ipairs({ 16, 23, 33, 40 }) do
        confirm(lookup(data, region, 1) and not lookup(data, region, 5))
        levels[region] = { 1, 2, 3, 4 }
    end
    for region, depths in pairs(levels) do
        for _, level in ipairs(depths) do
            roles(confirm, open, exercise, region, true, nil, level, configure)
            roles(confirm, open, exercise, region, false, nil, level, configure)
            roles(confirm, open, exercise, region, true, 'retaken', level, configure)
            roles(confirm, open, exercise, region, false, 'retaken', level, configure)
        end
    end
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
        alias = '30/31 wrong history',
        failed = '30/31 wrong parapet',
        ['modules log'] = '31/31 ok',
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
    regionalRoles(confirm, open, exercise, fixture, source)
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
    confirm(h.messages[1] == 'DF modules 31/31 ok', h.messages[1])
    confirm(h.values['df.field'] == '32:1:18:1' and not next(h.signals))
    order(confirm, open, values, 1)
    order(confirm, open, values, 1, 'nested')
    order(confirm, open, values, 0, 'refused')
    order(confirm, open, values, 0, 'raised')
end
