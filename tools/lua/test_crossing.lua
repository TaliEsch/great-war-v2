-- Offline complete round trip: real mailbox, fake engine and player, no map mutation.
local function returned(env, transport, field, pair)
    local box = transport.mailbox()
    local frame = env.settlement.frame
    local first = assert(frame(env, box.api, nil, false, true))
    local function wire(report)
        return env.carry.encode(report, first.ticket, field, env.rt.util)
    end
    box.values = {
        ['df.field'] = table.concat({ field.region, field.depth, field.age, field.previous }, ':'),
        ['df.begin'] = wire(pair.opening),
        ['df.end'] = wire(pair.report),
    }
    box.returned = true
    local saved = assert(frame(env, box.api, first, true, true))
    assert(saved.prior, 'no prior')
    local cold = transport.mailbox()
    cold.vm = 7
    return cold, assert(frame(env, cold.api, saved, true, true))
end

local function engine(box)
    box.api.Log = function()
        return true
    end
    local calls = {}
    local receipt = {}
    function box.api.recreate(allow, ...)
        calls[#calls + 1] = { allow, ... }
        if not allow and box.fail then
            error('interrupted')
        end
        return true
    end
    function box.api.suppressed()
        return unpack(receipt)
    end
    return calls, receipt
end

local function rejected(confirm, request, box, state, calls)
    local saved = box.values['df.oldBegin']
    box.values['df.oldBegin'] = saved .. 'x'
    confirm(not request(true) and calls[#calls][1] == true)
    box.values['df.oldBegin'] = saved
    box.values['df.end'] = 'stale'
    confirm(not request(true))
    box.values['df.end'] = nil
    box.vm = box.vm + 1
    confirm(not request(true))
    box.vm = box.vm - 1
    local prior = state.prior
    state.prior = nil
    confirm(not request(true))
    state.prior = prior
    for _, call in ipairs(calls) do
        confirm(call[1] == true and #call == 1)
    end
    box.fail = true
    local result, why = request(true)
    confirm(not result and why:match('interrupted') and calls[#calls][1] == true)
    box.fail = nil
end

local function wrongModules(confirm, env, request, arrive, calls)
    local function blocked(expected)
        local before = #calls
        local aim, issue = request(true)
        confirm(not aim and issue:find(expected, 1, true) and #calls == before + 2)
        confirm(calls[before + 1][1] == true and calls[before + 2][1] == true)
        local actual, why = arrive(true)
        confirm(not actual and why:find(expected, 1, true))
    end
    local rule, book = env.history, env.book
    env.history = book
    blocked('wrong history rule')
    env.history, env.book = rule, { open = error }
    blocked('wrong field ledger')
    env.book = book
end

local function receiptChecks(confirm, arrive, receipt, offer)
    confirm(not arrive(false) and not arrive(true))
    receipt[1] = true
    for i = 2, 5 do
        local held = receipt[i]
        receipt[i] = 'other'
        confirm(not arrive(true))
        receipt[i] = held
    end
    local target = offer.target
    target.previous = 4
    confirm(not arrive(true))
    target.previous = 3
    target.age = 14
    confirm(not arrive(true))
    target.age = 16
    local landing = assert(arrive(true))
    confirm(landing.guard() and landing.visit.battle.ticket == offer.ticket .. '_1')
    confirm(landing.visit.battle.previous == 2 and landing.visit.battle.settled.age == 16)
    receipt[1] = false
    confirm(not landing.guard() and not pcall(landing.audited, {}))
end

-- Transport and engine doubles here isolate the receipt contract. The real
-- recovery and push planners separately reject a merely adjacent pair.
local function backState(confirm, e, transport, region, depth)
    local box = transport.mailbox()
    local frame = e.settlement.frame
    local start = assert(frame(e, box.api, nil, false))
    transport.deliver(e, box, region, 17, 0, 3, depth)
    local first = assert(frame(e, box.api, start, true))
    transport.deliver(e, box, region, 18, 1, 4, depth + 1)
    local wire =
        e.carry.gaps(first.ticket, first.prior.field, box.values['df.field'], { [3] = true }, e.rt.util)
    box.values['df.skipped'] = wire .. ','
    local bad, why = frame(e, box.api, first, true, true)
    confirm(bad and not why and not bad.landing and bad.prior and next(bad.older))
    local _, _, earlier = e.settlement.offer(e, box.api, bad)
    confirm(earlier and not earlier.missing)
    local clean = assert(frame(e, transport.mailbox().api, bad, true))
    confirm(clean.prior and next(clean.older) and not clean.landing)
    box = transport.mailbox()
    box.values['df.in'] = first.ticket
    transport.deliver(e, box, region, 18, 1, 4, depth + 1)
    box.values['df.skipped'] = wire
    local second = assert(frame(e, box.api, first, true))
    confirm(second.landing.ids[3] and box.values['df.gaps'] ~= wire)
    second.landing.ids[4] = true
    confirm(not frame(e, transport.mailbox().api, second, true))
    local kept = assert(frame(e, transport.mailbox().api, second, true, true))
    confirm(kept.prior and next(kept.older) and not kept.landing)
    second.landing.ids[4] = nil
    box = transport.mailbox()
    local state = assert(frame(e, box.api, second, true))
    return box, state
end

local function nomination(confirm, aim, wire, expected, region, depth, player)
    confirm(aim.leaf == expected and #wire == (expected and 6 or 5) and wire[6] == expected)
    confirm(wire[1] == false and wire[2] == region and wire[3] == depth and wire[4] == player and wire[5] == 2)
end

local function reopen(confirm, visit, fixture, source, region, depth, aim, wire, player, box)
    local host = visit(fixture, source, region, depth)
    local expected = depth == 1 and 'FAR_20X25_MAP_02_000_ALLIED_1918' or nil
    host.facts.instance = expected or host.facts.instance
    nomination(confirm, aim, wire, expected, region, depth, player)
    host.facts.age, host.facts.previous = 20, 2
    for k, v in pairs(box.values) do
        host.values[k] = v
    end
    local begin, offer = host.open()
    confirm(begin and offer and not host.values['df.origin'] and not host.values['df.before'])
    return offer, expected
end

local function live(confirm, crossing, e, box, offer, player, receipt, expected, region, depth)
    local function arrive()
        return crossing.arrive(true, e, box.api, offer, player)
    end
    receipt[1], receipt[2], receipt[3], receipt[4], receipt[5] = true, region, depth, player, 2
    receipt[6] = 'FAR_20X25_MAP_02_000_ALLIED_1916'
    confirm(not arrive())
    receipt[6] = expected
    local got = assert(arrive())
    confirm(got.guard() and got.report.age == 20 and not got.visit and got.target.age == 20)
    offer.target.previous = 3
    confirm(not arrive())
    offer.target.previous = 2
    receipt[5] = 1
    confirm(not got.guard() and not arrive())
end

local function earlierVisit(confirm, e, transport, crossing, fixture, source, visit, region, depth)
    local box, state = backState(confirm, e, transport, region, depth)
    local calls, receipt = engine(box)
    local player = region == 32 and 'ALLIED' or 'GERMAN'
    local function request()
        return crossing.request(true, e, box.api, state, player)
    end
    local function validated(env, here, a, there, b, target, missing)
        confirm(missing[3] == true and not missing[4])
        confirm(env == e and here.region == region and here.depth == depth and here.previous == 0)
        confirm(
            there.depth == depth + 1 and there.previous == 1 and target.depth == depth and target.previous == 2
        )
        confirm(a.report.count == 3 and b.report.count == 4 and a.opening.rows[3] ~= a.report.rows[3])
        return { age = target.age }
    end
    e.recover = { back = validated }
    local allow = false
    e.push = {
        check = function(env, target, report)
            confirm(env.util == e.rt.util and env.carry == e.carry and report.age == target.age)
            if allow then
                return 1
            end
            return nil, 'refused plan'
        end,
    }
    local aim, why = request()
    confirm(not aim and why:match('refused plan'))
    allow = true
    for _, key in ipairs({ 'df.before', 'df.after', 'df.origin', 'df.gaps' }) do
        local kept = assert(box.values[key], key)
        box.values[key] = kept .. 'x'
        confirm(not request())
        local h = visit(fixture, source, region, depth)
        for k, v in pairs(box.values) do
            h.values[k] = v
        end
        confirm(not h.open() and not h.values['df.in'] and not h.values['df.after'])
        box.values[key] = kept
    end
    for _, call in ipairs(calls) do
        confirm(call[1] == true)
    end
    aim = assert(request())
    local offer, expected =
        reopen(confirm, visit, fixture, source, region, depth, aim, calls[#calls], player, box)
    live(confirm, crossing, e, box, offer, player, receipt, expected, region, depth)
    e.recover, e.push = nil, nil
end

local function omissions(confirm, env, receipt, box, arrive)
    receipt[1] = true
    local pass = assert(arrive(true))
    local plan = assert(env.frontier.cross(env.carry, pass.field, pass.visit, pass.target, env.rt.util))
    local done = { ids = {}, missing = {}, side = plan.side }
    for key in pairs(plan.selected) do
        done.ids[key] = key + 1000
    end
    local id = plan.order[1].original.id
    done.ids[id] = nil
    box.values = {}
    confirm(not pcall(pass.audited, done) and not box.values['df.skipped'])
    done.missing[id] = 'lost'
    local put = box.api.KV_Set
    box.api.KV_Set = function(key, value)
        return put(key, value .. 'x')
    end
    pass = assert(arrive(true))
    confirm(not pcall(pass.audited, done) and not box.values['df.skipped'])
    box.api.KV_Set = put
    pass = assert(arrive(true))
    confirm(pass.audited(done) and box.values['df.skipped'] and not pcall(pass.audited, done))
end

local function sent(confirm, request, calls, region, player)
    local aim = assert(request(true))
    local wire = calls[#calls]
    confirm(calls[#calls - 1][1] and #wire == 5 and wire[1] == false and aim.count == 2)
    confirm(wire[2] == region and wire[3] == 3 and wire[4] == player and wire[5] == 3)
    return wire
end

local function recapture(confirm, env, lib, crossing, run, box)
    env.recover, env.push = lib('Recover'), lib('Push')
    local _, receipt = engine(box)
    local offer = {
        field = run.there,
        pair = run.second,
        target = run.target,
        earlier = { field = run.here, pair = run.first },
    }
    receipt[1], receipt[2], receipt[3], receipt[4] = true, 32, 1, 'ALLIED'
    receipt[5], receipt[6] = 4, run.target.instance
    local function arrive()
        return crossing.arrive(true, env, box.api, offer, 'ALLIED')
    end
    local no, why = arrive()
    confirm(not no and why:match('unverified landing'))
    offer.earlier.missing = {}
    local landing = assert(arrive())
    confirm(landing.guard() and landing.report.count == 8 and landing.report.age == 18)
    receipt[6] = nil
    confirm(not landing.guard() and not arrive())
end

return function(confirm, fixture, source, transport, start, push, visit, observed)
    local env, _, book = start(fixture, source)
    local _, _, _, lib = fixture.mechanic('carry', source)
    env.book, env.settlement, env.frontier = book, lib('Settlement'), lib('Frontier')
    local crossing = lib('Crossing')
    earlierVisit(confirm, env, transport, crossing, fixture, source, visit, 32, 1)
    earlierVisit(confirm, env, transport, crossing, fixture, source, visit, 19, 2)
    local _, run = observed(fixture, source, 32, 1, 'plain')
    recapture(confirm, env, lib, crossing, run, transport.mailbox())
    for _, region in ipairs({ 32, 19 }) do
        local player = region == 32 and 'ALLIED' or 'GERMAN'
        local _, old, field = push(fixture, source, region)
        local box, state = returned(env, transport, field, old.pair)
        local calls, receipt = engine(box)
        local function request(enabled)
            return crossing.request(enabled, env, box.api, state, player)
        end
        confirm(not request(false) and #calls == 0)
        confirm(not crossing.request(true, env, box.api, state, 'other'))
        rejected(confirm, request, box, state, calls)
        local wire = sent(confirm, request, calls, region, player)
        local host = visit(fixture, source, region, 3)
        host.facts.previous, host.facts.age = 3, 16
        for k, v in pairs(box.values) do
            host.values[k] = v
        end
        local begin, offer = host.open()
        confirm(begin and offer and not host.values['df.in'] and not host.open())
        local function arrive(enabled)
            return crossing.arrive(enabled, env, box.api, offer, player)
        end
        receipt[1] = false
        for i = 2, 5 do
            receipt[i] = wire[i]
        end
        offer.earlier = { missing = {} } -- an earlier leaf is not a veto on a forward receipt
        wrongModules(confirm, env, request, arrive, calls)
        receiptChecks(confirm, arrive, receipt, offer)
        omissions(confirm, env, receipt, box, arrive)
        confirm(begin() and not begin())
        host.final()
        confirm(host.values['df.field'] == region .. ':3:16:3')
    end
    return backState(confirm, env, transport, 32, 1).values
end
