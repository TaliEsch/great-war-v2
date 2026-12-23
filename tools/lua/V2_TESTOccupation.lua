-- P212. A human signal, never a scripted selection. No entry on load.
local bootstrap = require('MapScripts.V2_TESTSettlement')
local stock = require('MapScripts.V2_TESTPivot')
local beach = require('MapScripts.V2_TESTBeach')
local wound = require('MapScripts.V2_TESTWound')
local _, _, census = require('MapScripts.V2_TESTCarry')(nil, nil, nil, nil, nil, 'recovery')
local function log(t, text)
    assert(t.link.Log('INFO', 'Occupation ' .. text) == true, 'no receipt')
end
local function show(text)
    stock.message(Misc, Phase01_ObjectiveObjects.Bonus_02.Obj, text)
end
local function stop(t, why)
    if not t.stopped then
        t.stopped = true
        pcall(log, t, 'STOP ' .. tostring(why):sub(1, 100))
        pcall(show, 'STOP - do not Begin')
    end
end
local function run(t, fn, ...)
    if not t.stopped then
        local ok, err = pcall(fn, t, ...)
        if not ok then
            stop(t, err)
        end
    end
end
local function id(ref, why)
    assert(ref and PGGame.Is_Object_Valid(ref) == true, why)
    local n = PGGame.Get_Object_ID(ref)
    assert(n and n >= 1 and n < 2 ^ 31 and n == math.floor(n) and n ~= 32767, 'invalid object')
    assert(PGGame.Get_Object_By_ID(n) == ref, 'stale object')
    return n
end
local function occupant(t)
    local w = t.paid
    local x = assert(PGGame.Get_Object_By_ID(w.id), 'missing garrison site')
    assert(
        id(x, 'missing manned work') == w.id
            and id(PGGame.Get_Object_Owner_Player(x), 'missing trench owner') == t.seat.player,
        'lost trench'
    )
    assert(
        PGGame.Get_Object_Type_Name(x):upper() == 'FIRING_TRENCH_BASIC'
            and PGGame.Get_Object_Facing(x) == w.angle,
        'not south'
    )
    local set = assert(PGGame.Create_ObjectSet(), 'no set')
    PGGame.Get_Companies_Occupying_Trench(x, set)
    local found
    for ref in PGGame.ObjectSet_Values(set) do
        assert(not found and PGGame.Get_Trench_Occupied_By_Company(ref) == x, 'ambiguous occupant')
        assert(
            id(PGGame.Get_Object_Owner_Player(ref), 'missing company owner') == t.seat.player
                and PGGame.Get_Object_Type_Name(ref):upper() == 'COMPANY_INFANTRY_GERMAN',
            'not German rifles'
        )
        found = id(ref, 'missing garrison')
    end
    assert(t.link.Get_Trench_Occupied(w.id) == (found ~= nil), 'garrison mismatch')
    return found
end
local function sample(t, phase, man)
    if not t.ticket then
        return
    end
    local w = t.paid
    local hp, maximum = t.link.Get_Object_Health(w.id)
    assert(maximum == w.maximum and hp > 0 and hp <= maximum, 'bad manning read')
    if phase or hp ~= t.sample or man ~= t.rifles then
        local label = phase or (man and 'manned' or 'empty')
        log(
            t,
            'health '
                .. label
                .. ' '
                .. w.id
                .. ' hp='
                .. string.format('%.17g', hp)
                .. ' rifles='
                .. tostring(man)
        )
        t.sample = hp
    end
end
local function prompt(t)
    local man = occupant(t)
    sample(t, nil, man)
    if man ~= t.rifles or not t.prompted then
        local east = t.sold == t.east
        local where = east and 'East ' or 'West '
        local empty = east and ' empty / man 980,14020' or ' empty / man -3820,12420'
        local text = where .. t.paid.id .. (man and ' R' .. man .. ' Begin' or empty)
        log(t, text)
        show(text)
        t.rifles, t.prompted = man, true
    end
end
local function scatter(t, frame)
    local facts = {}
    for _, site in ipairs(frame.sites.works) do
        local w = site.original
        facts[#facts + 1] = {
            instance = frame.cfg.instance,
            region = frame.cfg.region,
            age = frame.cfg.age,
            tag = w.tag,
            x = w.x,
            y = w.rawY,
            before = w.hp,
            after = site.final.hp,
        }
    end
    local rt = bootstrap.start(require, 'craters')
    local place = require('MapScripts.V2_Craters')(rt, function()
        return t.deploy and not t.stopped
    end)
    return place(facts)
end
local function report(t, phase)
    local cfg = t.field
    local rows = census(t.link, t.read, t.runtime, cfg, t.links, t.baseline)
    if not rows then
        log(t, phase .. ' short')
        return nil
    end
    log(t, phase .. ' rows=' .. #rows)
    for i, row in ipairs(rows) do
        log(t, phase .. ' ' .. i .. ' ' .. row)
    end
    return {
        instance = cfg.instance,
        region = cfg.region,
        age = cfg.age,
        depth = cfg.depth,
        previous = cfg.previous,
        rows = rows,
        count = #rows,
    }
end
-- As in Turn.vacant, native deletion may leave the same handle marked Dead.
-- A different valid object at that ID is reuse, even if also marked Dead.
local function retired(t)
    local ref = PGGame.Get_Object_By_ID(t.sold)
    if ref then
        local valid = PGGame.Is_Object_Valid(ref)
        assert(
            valid == false
                or valid == true and ref == t.retired and PGGame.Is_Object_In_State(ref, 'Dead') == true,
            'sold ID live'
        )
    end
end
local function settlement(t, packet)
    retired(t)
    -- Dead sockets may truncate a Building scan even after both commands.
    -- A missing row is inconclusive, never permission to charge for the turn.
    local seen = {}
    for _, line in ipairs(packet.rows) do
        local n = assert(tonumber(line:match('^(%d+)|')), 'bad work')
        assert(not seen[n] and n ~= t.sold, 'stale enumeration')
        seen[n] = line
    end
    for old in pairs(t.seat.works) do
        local n = old == t.sold and t.new or old
        if not seen[n] then
            log(t, 'short settlement missing ' .. n)
            return nil
        end
    end
    for _, line in ipairs(packet.rows) do
        for label in line:gmatch(':(%d+):') do
            local peer = tonumber(label)
            assert(peer ~= t.sold, 'retired peer')
            if not seen[peer] then
                log(t, 'short settlement peer ' .. label)
                return nil
            end
        end
    end
    return seen
end
local function survey(t)
    local packet = report(t, t.sold and 'settle' or 'check')
    if not packet then
        return nil
    end
    if not t.sold then
        return t.seat.survey(packet)
    end
    local seen = settlement(t, packet)
    if not seen then
        return nil
    end
    return t.seat.survey(packet, t.sold, { id = t.new, line = seen[t.new] }, t.turned)
end
-- The AI may spend between callbacks. Compare its purse across each native
-- write only; the player's original quote stays locked throughout settlement.
local function write(t, operation, ...)
    local _, _, other = beach.balances(false, 1, true)
    local before = PGGame.Get_Player_Supply(other)
    local value, why = operation(...)
    local _, _, after = beach.balances(false, 1, true)
    assert(after == other and PGGame.Get_Player_Supply(after) == before, 'foreign charge')
    log(t, 'unchanged opposite supply=' .. before)
    return value, why
end
local function host(t, ask, plan)
    local function preview(name, player, x, y, angle)
        local tag = name == 'FIRING_TRENCH_BASIC' and 'B' or 'B03'
        local ok, kind, why, code =
            ask(t.link, player, { original = { tag = tag, id = t.sold, x = x, angle = angle }, y = y })
        assert(kind == name, 'unexpected design')
        return ok, why, code
    end
    local function changed(old, w, turned)
        assert(t.new == w.id and old == t.sold and turned == t.turned, 'mismatched receipt')
        assert(t.seat.changed(old, w, turned), 'custody')
        local amount = beach.balances(false, 1, true)
        log(t, 'settled ' .. old .. ' -> ' .. w.line .. ' supply=' .. amount)
        assert(turned, 'restored free')
        t.paid, t.retired = w, nil
        return true
    end
    return {
        game = PGGame,
        human = Is_Player_Human,
        guard = function(locked)
            local _, a = beach.balances(false, 1, true)
            return not t.stopped
                and t.deploy
                and not t.paid
                and id(a, 'missing commander') == t.seat.player
                and (not locked or t.hold)
        end,
        census = function()
            return survey(t)
        end,
        stop = function(why)
            stop(t, why)
        end,
        changed = changed,
        health = t.link.Get_Object_Health,
        occupied = t.link.Get_Trench_Occupied,
        links = t.link.Get_Trench_Links,
        show = function(card)
            local amount = beach.balances(false, 1, true)
            t.hold = true
            log(t, 'quote ' .. card .. ' supply=' .. amount)
            show('HOLD / answer the order only')
            Misc.StartTacticalStrategicGameEvent(card)
        end,
        sell = function(n)
            assert(t.seat.works[n] and not t.sold, 'wrong sale')
            t.retired = PGGame.Get_Object_By_ID(n)
            assert(id(t.retired, 'missing sale target') == n, 'sale identity')
            t.sold = n
            log(t, 'sell ' .. n)
            return write(t, stock.sell, n)
        end,
        preview = preview,
        place = function(player, name, x, y, angle)
            local ref, why = write(t, stock.place, player, name, x, y, angle)
            if ref then
                t.new, t.turned = id(ref, 'missing replacement'), name == 'FIRING_TRENCH_BASIC'
                log(t, 'built ' .. t.new .. ' ' .. name)
            end
            return ref, why
        end,
        wound = function(n, hp)
            assert(n == t.new and not plan[n], 'unexpected wound')
            plan[n] = hp
            t.correct = write(t, wound, 'restore', n, hp, plan, t.ticket ~= nil)
            return true
        end,
        debit = function(player, price)
            write(t, stock.debit, player, price)
        end,
    }
end
local function selected(t, data, active)
    if not t.callbacks or not t.deploy or t.paid then
        return
    end
    local player = id(data.Player, 'missing signal player')
    if player ~= t.seat.player then
        return
    end
    assert(data.IsSelected == active, 'uncertain selection')
    -- Continue and the last live checks have already bound a single sale.
    -- Destruction may emit an empty or expired release after rebuilding. It
    -- cannot revoke that sale or authorize any action. Never extract its ID.
    if not active and t.sold then
        local ref = data.Object
        if ref and ref ~= t.retired then
            assert(PGGame.Is_Object_Valid(ref) == false, 'different live release')
        end
        log(t, 'post-sale release player=' .. player .. ' sold=' .. t.sold)
        return
    end
    local n = id(data.Object, 'missing selection object')
    log(t, (active and 'select ' or 'release ') .. player .. ' ' .. n)
    if active then
        t.callbacks.select(player, n)
    else
        t.callbacks.unselect(player, n)
    end
end
local function settled_scenery(t)
    if t.verify then
        t.delay = t.delay - 1
        if t.delay == 0 then
            local verify = t.verify
            t.verify = nil
            local ok, count = pcall(verify)
            log(t, 'craters ' .. (ok and 'placed ' or 'not confirmed ') .. tostring(count):sub(1, 80))
        end
    end
end
local function tick(t)
    if not t.deploy then
        return
    end
    settled_scenery(t)
    if not t.callbacks then
        return
    end
    if not t.paid then
        t.callbacks.tick()
    end
    if t.paid and not t.stopped then
        prompt(t)
    end
end
local function phase(t, data)
    local name = data.PhaseName
    if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT' and not t.deploy and not t.closed then
        return
    end
    if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not t.deploy and not t.closed then
        t.deploy = true
    else
        t.closed, t.deploy = true, false
        if t.callbacks then
            t.callbacks.close()
        end
    end
end
local function answer(t, data)
    if t.hold and not t.paid and t.deploy then
        log(t, 'answer ' .. tostring(data.ScriptString):sub(1, 40))
        t.callbacks.answer(data.StrategicEvent, data.ScriptString)
        if data.ScriptString == 'V2_REVERSE_KEEP_CONFIRM' then
            stop(t, 'kept')
        end
    end
end
local function install(t)
    local start, signal, timer =
        GamePhaseStarted_Handler, ServerTacticalStrategicScriptEvent_Handler, CTrenchPauseTimer
    function GamePhaseStarted_Handler(data, ...)
        run(t, phase, data)
        return start(data, ...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        run(t, answer, data)
        return signal(data, ...)
    end
    local function after(...)
        run(t, tick)
        return ...
    end
    function CTrenchPauseTimer(...)
        return after(timer(...))
    end
    assert(
        Register_Global_Signal('ObjectSelected', function(data)
            run(t, selected, data, true)
        end),
        'no ObjectSelected'
    )
    assert(
        Register_Global_Signal('ObjectUnselected', function(data)
            run(t, selected, data, false)
        end),
        'no ObjectUnselected'
    )
end
local function archive(t, label, packet)
    if label == 'begin' then
        t.first = packet
    elseif label == 'battle' then
        t.checked = true
    else
        assert(label == 'closing' and t.checked and t.sold == t.east, 'incomplete hold')
        local pair = { opening = t.first, report = packet }
        assert(t.rule.valid(pair, t.field, 0, t.runtime.util), 'invalid hold')
        local function stage(key, value)
            bootstrap.empty(t.link, key)
            local text = t.rule.encode(value, t.ticket, t.field, t.runtime.util)
            assert(t.link.KV_Set(key, text) == true and t.link.KV_Get(key) == text, 'lost June line')
        end
        stage('c3.start', pair.opening)
        stage('c2.out', pair.report)
        log(t, 'hold reported ' .. t.ticket)
    end
end
local function rifles(t, label)
    assert(occupant(t) == t.rifles, 'missing company')
    local hp = require('V2.Turn').strength(PGGame, t.rifles)
    log(
        t,
        label .. ' manned ' .. t.paid.id .. ' rifles=' .. t.rifles .. ' strength=' .. string.format('%.17g', hp)
    )
    return hp
end
-- Only between the stock Begin callback and our opening receipt. Check
-- the *whole* graph before writing and read it back even on refusal.
local function correct(t, packet)
    local w = t.paid
    local current = t.seat.manned(packet, w.id)
    if current.hp == w.hp then
        return packet
    end
    assert(t.sold == t.east and t.correct and not t.attempted, 'unplanned correction')
    t.attempted = true
    local strength = rifles(t, 'before')
    local supply = beach.balances(false, 1, true)
    local accepted, reason = pcall(t.correct, w.id, w.hp)
    log(t, 'correction ' .. (accepted and 'accepted' or 'failed ' .. tostring(reason):sub(1, 90)))
    assert(supply == beach.balances(false, 1, true), 'correction cost')
    assert(rifles(t, 'after') == strength, 'garrison hurt')
    local after = assert(report(t, 'readback'), 'short correction')
    local measured = t.seat.manned(after, w.id)
    if not accepted or measured.hp ~= w.hp then
        log(t, 'damage NOT restored exactly; observe only')
    end
    return after
end
local function first_census(t, packet)
    assert(not t.opening, 'repeated Begin')
    t.opening = true
    if t.ticket then
        sample(t, 'begin', occupant(t))
        packet = correct(t, packet)
    end
    local ok, captured = pcall(t.seat.begin, packet)
    if not ok then
        -- manned() accepted THIS exact packet immediately above. Only the
        -- still-full paid work may differ; never mask another census error.
        assert(t.attempted and tostring(captured):find('wrong damage', 1, true), tostring(captured))
        log(t, 'strict damage failed; continue census')
    else
        assert(captured[t.paid.id] and captured[t.paid.id].occupied, 'empty opening')
    end
    t.begin = true
    return packet
end
local function inspect(t, label)
    assert(t.closed and t.paid and t.rifles and not t.stopped, 'no manned receipt')
    local packet = assert(report(t, label), 'short battle')
    if label == 'begin' then
        packet = first_census(t, packet)
    else
        assert(t.begin, 'missed Begin')
        t.rule.fieldworks(packet, t.field, t.runtime.util)
    end
    if label ~= 'closing' then
        rifles(t, label)
    end
    if t.ticket then
        archive(t, label, packet)
    end
    log(t, label .. ' complete')
end
local function scenery(t, frame)
    local ran, ok, count = pcall(scatter, t, frame)
    if ran and ok and type(count) == 'function' then
        t.verify, t.delay = count, 10
        log(t, 'craters pending')
        return
    end
    log(
        t,
        'craters ' .. (ran and ok and 'placed ' or 'not confirmed ') .. tostring(ran and count or ok):sub(1, 80)
    )
end
local function setup(t, frame, read, links, baseline, seat, ask, plan)
    assert(
        t.deploy and not t.stopped and not t.seat and seat.side == 'F2' and seat.heading == 'south',
        'wrong phase'
    )
    t.seat, t.read, t.links, t.baseline = seat, read, links, baseline
    t.runtime, t.link = frame.runtime, frame.link
    t.rule = t.runtime.modules[1].rule
    t.field = t.rule.receiving(frame.cfg, t.runtime.util)
    if t.field.remember then
        t.ticket = frame.ticket .. '_B'
    end
    for n, w in pairs(seat.works) do
        log(t, 'captured ' .. w.line)
        if math.abs(w.x - 980) < 1 and math.abs(w.rawY - 14020) < 1 then
            assert(not t.east and w.tag == 'B03' and w.hp <= 317.5, 'wrong east')
            t.east = n
        end
    end
    assert(t.east and survey(t)[t.east], 'no east')
    scenery(t, frame)
    local rt = bootstrap.start(require, 'parapet')
    local callbacks = require('V2.Turn').open(true, host(t, ask, plan), seat, t.rule, rt)
    assert(t.link.On_Before_Cache_Tactical(function()
        run(t, inspect, 'closing')
    end) == true, 'no closure')
    show('Select east ' .. t.east .. ' at 980,14020')
    log(t, 'ready ' .. t.east)
    t.callbacks = callbacks
    return function(label)
        run(t, inspect, label)
    end
end
-- A native hold must be read before any order. No callbacks, sale, wound,
-- placement or requisition are armed in this VM. Consume the tag even on error.
local function revisit(t, link, read, links, tag)
    assert(link.KV_Del('hold.ticket') == true, 'spent hold')
    local ticket = assert(tag:match('^(R19_[1-9]%d*)_B$'), 'bad hold')
    local rt, _, cfg = bootstrap.start(require, 'carry')
    assert(cfg.occupation and cfg.verdun and cfg.remember and #tag <= 32, 'not a hold')
    local rule, util = rt.modules[1].rule, rt.util
    t.rule, t.runtime, t.link, t.read, t.links, t.baseline = rule, rt, link, read, links, {}
    local function take(key, label, field)
        local text = link.KV_Get(key)
        assert(link.KV_Del(key) == true, 'lost hold report')
        return rule.decode(text, label, field, util)
    end
    local first = take('hold.first', ticket, cfg)
    local last = take('hold.last', ticket, cfg)
    local sites = rule.southward(first, last, cfg, util)
    local field = rule.receiving(cfg, util)
    local opening = take('c3.first', tag, field)
    local closing = take('c3.last', tag, field)
    assert(rule.valid({ opening = opening, report = closing }, field, 0, util), 'bad June hold')
    local before, actor, _, age = beach.balances(true, 1, true)
    local funds = PGGame.Get_Player_Supply(actor)
    t.field = util.copy(field)
    t.field.previous, t.field.age = field.previous + 1, age
    log(t, 'native supply=' .. before)
    local pristine
    return function(label)
        assert(t.deploy and not t.stopped and not t.callbacks, 'not a fresh deployment')
        if label == 'pristine' then
            local seen = assert(report(t, 'native'), 'short hold')
            local count, healed = rule.repeat_visit(closing, seen, field, age, util)
            pristine = seen
            log(t, 'matched ' .. tag .. ' works=' .. count .. ' healed=' .. healed)
            scenery(t, { cfg = cfg, sites = sites })
        elseif label == 'settled' then
            -- Later French deployment may already differ; log it separately.
            local later = assert(report(t, 'later'), 'short update')
            rule.settled_hold(pristine, later, t.field, util)
            local amount, player = beach.balances(true, 1, true)
            assert(actor == player and PGGame.Get_Player_Supply(player) == funds, 'unexpected German debit')
            log(t, 'hold complete supply=' .. amount)
            show('July hold checked / exit')
        else
            assert(label == 'restore', 'do not Begin')
        end
    end
end
return function()
    local t = {}
    return {
        revisit = function(...)
            return revisit(t, ...)
        end,
        setup = function(...)
            local ok, inspect_order = pcall(setup, t, ...)
            if not ok then
                stop(t, inspect_order)
                error(inspect_order)
            end
            return inspect_order
        end,
        bind = function()
            install(t)
        end,
    }
end
