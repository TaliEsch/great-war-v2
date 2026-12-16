-- Synthetic receipts, not a VM or a claim about native delivery. Optional
-- argument: private ModTools/src/lua/ for restricted globals and stock pool.
local _, confirm, fixture = dofile('tools/lua/harness.lua')
local source = arg[1]
local rule, cfg, rt, _, load, sandbox = fixture.mechanic('crises', source)
rt.modules = { { rule = rule, data = cfg } }
confirm(not rt.config.enabled and not rt.config.effects and not rt.core.operations.event)
confirm(not debug.getupvalue(rule.step, 1) and not debug.getupvalue(rule.valid, 1))
rt.config.enabled = true
local allied, central = 'Faction1_Strategic', 'Faction2_Strategic'
local root
local out, runs = nil, 0
local function new(round)
    runs = runs + 1
    root = rt.hooks.start(rt, round or 21, nil, false, function(name)
        return name
    end)
end
local function reload()
    root = rt.hooks.start(rt, root.round, root, true)
end
local function state()
    return root.slots.crises.data
end
-- This copy of Core records candidates only. Never invoke an engine operation.
rt.core.operations.event = function(_, _, _, intent, _, event)
    confirm(not out and event.kind == 'round' and intent.side == allied and intent.expires == event.round + 1)
    local card = confirm(state().card)
    confirm(intent.object_type == cfg[card].object_type and intent.cause == cfg[card].cause)
    confirm(intent.id == 'V2_crises_' .. card .. '_' .. event.round)
    out = intent
end
local function send(event)
    out = nil
    rt.core.dispatch(rt, root, event)
    confirm(not root.slots.crises.disabled and not next(root.active))
    return out
end
local function fact(round, month, supply, resources, side)
    return {
        kind = 'round',
        round = round,
        side = side or allied,
        payload = { year = 1916, month = month, supply = supply, resources = resources },
    }
end
local function november(supply, resources, will, round)
    local e = fact(round or 24, 11, supply, resources)
    e.payload.national_will = will
    return e
end
local function callback(q, kind, result)
    return {
        kind = kind,
        round = q.expires - 1,
        side = q.side,
        object_type = q.object_type,
        id = q.id,
        result = result,
        payload = kind == 'completion' and { start = q.expires - 1 } or nil,
    }
end
local function receipt(q, result)
    confirm(not send(callback(q, 'event_result', result)))
end
local function complete(q, result)
    confirm(not send(callback(q, 'completion', result)))
end
local function september()
    new()
    confirm(not send(fact(22, 9, 800, 2000)))
end
local function offer()
    september()
    return assert(send(fact(23, 10, 800, 2000)))
end
local function arm()
    local q = offer()
    receipt(q, 'accepted')
    complete(q, 'success')
    confirm(state().phase == 'armed')
end
local function no_return()
    confirm(not send(november(2000, 2000, 500)))
    confirm(not send(november(2000, 2000, 500, 25)))
    confirm(state().phase == 'closed')
end

local function calendars()
    -- Both calendars; even a shifted round number must use the supplied date.
    for _, start in ipairs({ 1, 18 }) do
        for _, side in ipairs({ allied, central }) do
            new(start)
            for n = start + 1, 22 do
                local e = fact(n, (n + 10) % 12 + 1, 800, 2000, side)
                e.payload.year = 1914 + math.floor((n + 10) / 12)
                confirm(not send(e))
            end
            local q = send(fact(23, 10, 800, 2000, side))
            confirm((q ~= nil) == (side == allied))
            no_return() -- no receipt
        end
    end
    new(30)
    confirm(not send(fact(31, 9)))
    assert(send(fact(32, 10, 700, 1100)))
    new(22)
    confirm(not send(fact(23, 10, 800, 2000))) -- no September
    september()
    confirm(not send(fact(24, 10, 800, 2000)))
    arm()
    confirm(not send(november(800, 2000, 500, 25)))
end
calendars()

local function malformed_months()
    -- A malformed earlier month must not be forgotten when valid dates resume.
    for _, date in ipairs({
        { 1915, 13 },
        { 1915, 0 },
        { 1916, 8.5 },
        { 1915.5, 8 },
        { 0, 8 },
        { '1915', 8 },
        {
            1915,
            '8',
        },
    }) do
        new(20)
        local early = fact(21, date[2], 800, 2000)
        early.payload.year = date[1]
        confirm(not send(early) and state().phase == 'closed')
        confirm(not send(fact(22, 9, 800, 2000)))
        confirm(not send(fact(23, 10, 800, 2000)) and state().phase == 'closed')
    end

    -- Call step without Core's defensive copy: acceptance must preserve the input.
    do
        local q = offer()
        local before = state()
        local after, intents = rule.step(before, callback(q, 'event_result', 'accepted'), cfg)
        confirm(before.phase == 'offered' and before.card == 'ballot' and before.start == 23)
        confirm(after ~= before and after.phase == 'started' and after.card == 'ballot' and after.start == 23)
        confirm(not next(intents))
    end
end
malformed_months()

local function adverse_offers()
    -- Apply the very same adverse cases to opening and follow-up snapshots.
    for _, month in ipairs({ 10, 11 }) do
        local function check(change, expected)
            if month == 10 then
                september()
            else
                arm()
            end
            local e = month == 10 and fact(23, 10, 700, 1100) or november(700, 1000, 994)
            change(e, e.payload)
            confirm((send(e) ~= nil) == expected)
            if not expected then
                confirm(state().phase == 'closed')
            end
        end
        check(function() end, true)
        check(function(_, p)
            p.national_will = nil
        end, month == 10)
        check(function(_, p)
            p.national_will = 1
        end, true)
        for _, v in ipairs({ -1, 0, 1.5, 995, 999, 1000, '994', false }) do
            check(function(_, p)
                p.national_will = v
            end, month == 10)
        end
        check(function(e)
            e.side = central
        end, false)
        check(function(e)
            e.side = nil
        end, false)
        check(function(e)
            e.payload = nil
        end, false)
        check(function(_, p)
            p.year = 1917
        end, false)
        check(function(_, p)
            p.month = p.month - 1
        end, false)
        check(function(_, p)
            p.resources = p.resources - 1
        end, false)
        check(function(_, p)
            p.supply = 699
        end, false)
        check(function(_, p)
            p.supply = 9999900
        end, month == 10)
        for _, key in ipairs({ 'supply', 'resources' }) do
            check(function(_, p)
                p[key] = nil
            end, false)
            for _, v in ipairs({ -1, 0, 1500.5, 10000000, '2000', true }) do
                check(function(_, p)
                    p[key] = v
                end, false)
            end
        end
    end
end
adverse_offers()

local function wrong_identity()
    -- The adapter drops raw indices. Even an accidental opaque 1 is not evidence.
    do
        local q = offer()
        receipt(q, 'accepted')
        local e = callback(q, 'completion', 'failed')
        e.payload.choice = 1
        confirm(not send(e))
        no_return()
    end

    -- Wrong pending identity cannot consume a request or authorize anything.
    for _, kind in ipairs({ 'event_result', 'completion' }) do
        for _, field in ipairs({ 'id', 'round', 'side', 'object_type', 'payload' }) do
            if kind == 'completion' or field ~= 'payload' then
                local q = offer()
                if kind == 'completion' then
                    receipt(q, 'accepted')
                end
                local e = callback(q, kind, kind == 'completion' and 'success' or 'accepted')
                e[field] = ({
                    id = 'another',
                    round = 22,
                    side = central,
                    object_type = cfg.relief.object_type,
                    payload = { start = 22 },
                })[field]
                confirm(not send(e))
                e[field] = nil
                confirm(not send(e))
                confirm(state().phase == (kind == 'completion' and 'started' or 'offered'))
                no_return()
            end
        end
    end
end
wrong_identity()
local function terminal_results()
    for _, result in ipairs({ 'refused', 'deferred', 'unknown' }) do
        local q = offer()
        receipt(q, result)
        receipt(q, 'accepted')
        complete(q, 'success')
        no_return()
    end
    for _, result in ipairs({ 'failed', 'expired', 'unknown' }) do
        local q = offer()
        receipt(q, 'accepted')
        complete(q, result)
        complete(q, 'success')
        no_return()
    end
    do
        local q = offer()
        complete(q, 'success') -- unbuffered, too early
        receipt(q, 'accepted')
        no_return()
        complete(q, 'success') -- too late
        confirm(state().phase == 'closed')
    end
end
terminal_results()

-- Proposed adapter simulation only. Reserve then buffer a synchronous native
-- terminal signal; don't pass an index through or re-enter Core during start.
local function simulate(q, reply, index)
    local pending, buffer = q, nil
    local function success(raw)
        confirm(raw.EventObjectType == pending.object_type and raw.StartingTurn == root.round)
        confirm(not buffer and state().phase == 'offered')
        buffer = callback(pending, 'completion', 'success')
        buffer.payload.start = raw.StartingTurn
    end
    local function start()
        success({ EventObjectType = q.object_type, StartingTurn = root.round, PlayerChoiceIndex = index })
        return reply
    end
    local result = start()
    receipt(q, result == true and 'accepted' or result == false and 'refused' or 'unknown')
    confirm(not send(buffer))
end
local function buffered_results()
    for _, index in ipairs({ false, 0, 1, 2, -1 }) do
        local q = offer()
        reload()
        confirm(not send(fact(23, 10, 800, 2000)))
        simulate(q, true, index or nil)
        complete(q, 'success')
        reload()
        confirm(not send({ kind = 'ownership', round = 23, region = 'STRATEGIC_REGION_42' }))
        local nextq = assert(send(november(700, 1000, 500)))
        confirm(nextq.object_type == 'V2_CRISES_AUS_RELIEF')
        receipt(nextq, 'accepted')
        reload()
        complete(nextq, 'success')
        complete(nextq, 'success')
        reload()
        confirm(not send(fact(25, 10, 800, 2000)) and state().phase == 'closed')
    end
    simulate(offer(), false, 1)
    no_return()
    simulate(offer(), nil, 1)
    no_return()
    for _, bad in ipairs({
        { phase = 'armed', start = 22 },
        { phase = 'closed', start = 23 },
        { phase = 'started', start = 23, card = 'other' },
        { phase = 'armed', start = 23, choice = 1 },
        { phase = 'offered', start = 23 },
    }) do
        offer()
        root.slots.crises.data = bad
        confirm(not pcall(reload))
    end
end
buffered_results()

-- Simulated post-stock admission, never a random draw or a claim that we
-- have an idle-slot API. Unknown clearance and every conflict deny the start.
local function busy(gate)
    return gate.clear ~= true
        or gate.tutorial
        or gate.ai
        or gate.unread
        or gate.stored
        or gate.delayed
        or gate.mission
        or gate.choice
end
local function admit(q, original, current, gate)
    local a, b = original.payload, current.payload
    if
        busy(gate)
        or current.round ~= q.expires - 1
        or current.side ~= q.side
        or a.year ~= b.year
        or a.month ~= b.month
        or a.supply ~= b.supply
        or a.resources ~= b.resources
        or (q.object_type == cfg.relief.object_type and a.national_will ~= b.national_will)
    then
        receipt(q, 'deferred')
        return false
    end
    simulate(q, true)
    return true
end
local function compete(gate, change)
    local a, b = fact(23, 10, 800, 2000), fact(23, 10, 800, 2000)
    if change then
        change(b)
    end
    september()
    if not admit(assert(send(a)), a, b, gate) then
        no_return()
        return false
    end
    return true
end
confirm(compete({ clear = true }) and not compete({}))
for _, flag in ipairs({ 'ai', 'tutorial', 'unread', 'stored', 'delayed', 'mission', 'choice' }) do
    confirm(not compete({ clear = true, [flag] = true }))
end
confirm(not compete({ clear = true }, function(b)
    b.payload.resources = 1099
end))
confirm(not compete({ clear = true }, function(b)
    b.payload.supply = 799
end))
confirm(not compete({ clear = true }, function(b)
    b.round = 24
end))
arm()
local nov = november(800, 2000, 500)
confirm(not admit(assert(send(nov)), nov, nov, { clear = true, mission = true }))
confirm(not send(november(800, 2000, 500, 25)))

-- Compare independent snapshots. Even a still-affordable change is stale.
local function recheck(will)
    arm()
    local a, b = november(800, 2000, 994), november(800, 2000, will)
    local started = admit(assert(send(a)), a, b, { clear = true })
    confirm(state().phase == 'closed')
    return started
end
confirm(recheck(994) and not recheck(993) and not recheck(995) and not recheck(nil))

local function stock_pool()
    -- With private sources, invoke the real stock pool over its initial flags
    -- (not an actual played campaign). Force no regional rolls, vary mission cap.
    if source then
        local e = sandbox()
        e.math = {
            random = function()
                return 0.9
            end,
        }
        load(source .. 'lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua', e)
        local m = e.TGWStrategicEventManager
        for _, pool in ipairs({ m.StrategicEventsShared, m.StrategicEventsFaction1 }) do
            for name, data in pairs(pool) do
                m.StrategicEventsList[name] = data
            end
        end
        for _, start in ipairs({ 1, 18 }) do
            for _, n in ipairs({ 23, 24 }) do
                m.StartingTurn, m.EventTurnTracker, m.ActiveObjectiveEvents = start, n, 0
                local _, _, history, missions, choices = m:PoolViableEvents()
                confirm(#history == 0 and #missions > 0 and #choices == 3)
                confirm(not compete({ clear = true, mission = missions[1], choice = choices[1] }))
                m.ActiveObjectiveEvents = 2
                local _, _, _, blocked, again = m:PoolViableEvents()
                confirm(#blocked == 0 and #again == 3)
            end
        end
        print('Stock pool: 8 synthetic snapshots')
    end
end
stock_pool()

-- Read the proposed native amounts, not a second balance table. This is
-- deliberately tied to our simple, trusted Markdown fragment, not an XML parser.
local f = assert(io.open('docs/designs/crises.md'))
local text = f:read('*a')
f:close()
local function prices(card)
    local xml = assert(text:match('Name="' .. cfg[card].object_type .. '"(.-)</ObjectTypeClass>'))
    assert(xml:find('<DisplayFromUnreadQueue>False</DisplayFromUnreadQueue>'))
    local terms = {}
    for i = 1, 2 do
        local branch = assert(xml:match('<FactionChoiceRewards0' .. i .. '>(.-)</FactionChoiceRewards'))
        assert(branch:find('<Faction>Faction1_Strategic</Faction>'))
        local t = { Supply = 0, Resources = 0, NationalWill = 0 }
        for k, v in branch:gmatch('<CurrencyType>(%w+)</CurrencyType><Amount>(%-?%d+)</Amount>') do
            t[k] = t[k] + tonumber(v)
        end
        terms[i] = t
    end
    return terms[1], terms[2]
end
local appeal, depots = prices('ballot')
local parcels, stores = prices('relief')
local function check_prices()
    confirm(
        appeal.NationalWill == 0
            and depots.NationalWill == 0
            and parcels.Resources == 0
            and stores.Resources == 0
    )
    confirm(appeal.Resources == -100 and appeal.Supply == 0 and depots.Supply == -200 and depots.Resources == 0)
    confirm(
        parcels.Supply == -200
            and parcels.NationalWill == 5
            and stores.Supply == 100
            and stores.NationalWill == 0
    )
    confirm(cfg.max_will == 999 and cfg.relief.will_gain == parcels.NationalWill)
end
check_prices()
local will = 994
local pairs_checked, split = 0, 0
local function compare_pairs()
    for _, s in ipairs({ 700, 800, 899, 900, 2000 }) do
        for _, r in ipairs({ 1100, 2000 }) do
            local eligible = {}
            for i, price in ipairs({ appeal, depots }) do
                september()
                local q = assert(send(fact(23, 10, s, r)))
                simulate(q, true)
                local supply, resources = s + price.Supply, r + price.Resources
                confirm(supply >= 500 and resources >= 1000)
                eligible[i] = send(november(supply, resources, will)) ~= nil
                confirm(eligible[i] == (supply >= 700))
                if eligible[i] then
                    confirm(supply + parcels.Supply >= 500 and supply + stores.Supply > supply + parcels.Supply)
                    confirm(parcels.NationalWill > stores.NationalWill)
                    confirm(will + parcels.NationalWill == 999)
                end
            end
            pairs_checked = pairs_checked + 1
            if eligible[1] ~= eligible[2] then
                split = split + 1
            end
        end
    end
    confirm(split == 6)
end
compare_pairs()
-- The very same affordable pair loses both follow-ups at the first unsafe Will.
for _, price in ipairs({ appeal, depots }) do
    september()
    simulate(assert(send(fact(23, 10, 2000, 2000))), true)
    confirm(not send(november(2000 + price.Supply, 2000 + price.Resources, 995)))
    confirm(state().phase == 'closed')
end
-- Reverse the apparent association: identical October stock, 100 Resources
-- used elsewhere before November. Only the depot choice now keeps both floors.
for _, price in ipairs({ appeal, depots }) do
    september()
    local q = assert(send(fact(23, 10, 2000, 1100)))
    simulate(q, true, 1)
    local eligible = send(november(2000 + price.Supply, 1100 + price.Resources - 100, 500))
    confirm((eligible ~= nil) == (price == depots))
end
-- At 700 Supply only returning stores preserves the 500 warning floor
-- after one more 100-Supply commitment. Relief instead wins on Will.
confirm(700 + parcels.Supply - 100 < 500 and 700 + stores.Supply - 100 >= 500)
confirm(2000 + parcels.Supply - 100 >= 500 and parcels.NationalWill > stores.NationalWill)
print(('Crises: %d synthetic starts, %d price pairs, %d split follow-ups'):format(runs, pairs_checked, split))
