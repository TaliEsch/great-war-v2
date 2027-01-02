-- Fake one-shot bridge. No selector, callbacks, actual progress or game saves.
local function mailbox()
    local box = { values = {}, vm = 31, returned = false, calls = 0, reads = {} }
    box.api = {
        Is_Tactical_Return = function()
            box.calls = box.calls + 1
            return box.returned
        end,
        Consume_Tactical_Return = function()
            assert(box.returned, 'no return to consume')
            box.returned = box.stuck == true
            return true
        end,
        Get_Info = function()
            return { vm_id = box.vm }
        end,
        KV_Del = function(key)
            if key == box.locked then
                return nil, 'rejected'
            end
            local old = box.values[key]
            box.values[key] = nil
            return old ~= nil
        end,
        KV_Get = function(key)
            box.reads[key] = true
            if key == box.bad then
                return nil, 'unavailable'
            end
            return box.values[key]
        end,
        KV_Set = function(key, value)
            assert(#value <= 16384 and not box.values['df.in'], 'oversized or already committed')
            if key ~= box.drop then
                box.values[key] = value
            end
            return true
        end,
    }
    return box
end

-- The selected tactical adapter drains the entire request before writing.
local function deliver(e, box, region, age, previous, limit, depth, heading)
    -- The legacy replays substitute the north-facing B03 model, not the south-facing B.
    heading = heading or 270
    depth = depth or 2
    local ticket = assert(box.values['df.in'], 'missing campaign ticket')
    local map = assert(e.depth.field(e.depthData, region, depth, age, previous))
    local carry, util = e.carry, e.rt.util
    local data = carry.battle(e.carryData, map, age, previous, util)
    local function command(id, side, x, y)
        return carry.row(id, 'H', side, '001', false, x, y, 90, 2000, 2000) .. '#'
    end
    local packet = {
        instance = map.instance,
        region = region,
        depth = depth,
        age = age,
        previous = previous,
        count = limit,
        rows = {
            command(1, 'F1', map.homeX, map.homeY),
            command(2, 'F2', map.awayX, map.awayY),
        },
    }
    for id = 3, limit do
        packet.rows[id] = carry.row(id, 'B', 'F1', '001', false, id * 30, 400, heading, 800, 800) .. '#'
    end
    box.returned = true
    box.values = {
        ['df.field'] = table.concat({ region, depth, age, previous }, ':'),
        ['df.begin'] = carry.encode(packet, ticket, data, util),
    }
    packet.rows[3] = carry.row(3, 'B', 'F1', '011', false, 90, 400, heading, 731.5, 800) .. '#'
    box.values['df.end'] = carry.encode(packet, ticket, data, util)
    return data
end

local function cycle(confirm, env, frame, region, initial)
    local box = mailbox()
    local prior = assert(frame(env, box.api, initial, true)) -- cold manual reload, recycled VM id
    local ticket = box.values['df.in']
    confirm(ticket == 'DF_31_2' and ticket ~= initial.ticket and prior.prior == nil)
    local data = deliver(env, box, region, 28, 0, 192)
    local returned = assert(frame(env, box.api, prior, true))
    confirm(not box.returned and not box.values['df.begin'])
    confirm(returned.ticket == 'DF_31_3' and box.values['df.prior'] == region .. ':2:28:0')
    local cold = mailbox()
    cold.vm = 47
    local saved = assert(frame(env, cold.api, returned, true))
    local nextTicket = cold.values['df.in']
    confirm(nextTicket == 'DF_47_4' and returned.ticket == 'DF_31_3')
    for key, name in pairs({ ['df.oldBegin'] = 'opening', ['df.oldEnd'] = 'report' }) do
        local packet = env.carry.decode(cold.values[key], nextTicket, data, env.rt.util)
        confirm(packet.count == 192 and packet.rows[3] == returned.prior.root.slots.carry.data[name].rows[3])
        confirm(not pcall(env.carry.decode, cold.values[key], returned.ticket, data, env.rt.util))
    end
    deliver(env, cold, region, 29, 1, 3)
    local newer = assert(frame(env, cold.api, saved, true))
    confirm(newer.prior.field == region .. ':2:29:1' and newer.prior.root.slots.carry.data.report.count == 3)
    confirm(saved.prior.root.slots.carry.data.report.count == 192)
    return saved
end

local function guards(confirm, env, frame, first)
    local cfg = env.rt.config
    local function reject(box, saved, loading)
        local result, reason, phase = frame(env, box.api, saved, loading)
        confirm(not result and reason == 'unverified handoff' and not phase and not next(box.values))
    end
    reject(mailbox(), first, false)
    local box = mailbox()
    box.returned = true
    reject(box, nil, false)
    confirm(not box.returned)
    for _, key in ipairs({ 'effects', 'receipt' }) do
        cfg[key] = true
        reject(mailbox(), nil, false)
        cfg[key] = false
    end
    reject(mailbox(), { version = 1, ticket = 'DF_31_' .. cfg.max_round }, true)
    -- A bare ticket is not an intact prior. Never infer a field from it.
    box.returned, box.values['df.in'] = true, first.ticket
    reject(box, first, true)
end

local function faults(confirm, env, frame, first, held)
    local function refuse(box, saved)
        confirm(not frame(env, box.api, saved, true))
        confirm(not next(box.values))
    end
    for _, key in ipairs({ 'df.in', 'df.prior', 'df.oldBegin', 'df.oldEnd' }) do
        local box = mailbox()
        box.values[key] = 'stale'
        refuse(box, first)
        box.drop = key
        refuse(box, held)
    end
    for _, key in ipairs({ 'df.field', 'df.begin', 'df.end' }) do
        local box = mailbox()
        box.values['df.in'] = first.ticket
        deliver(env, box, 32, 21, 2, 3)
        box.values[key] = nil
        refuse(box, first)
        confirm(box.returned == false)
    end
    local box = mailbox()
    box.values['df.in'] = 'DF_93_2'
    deliver(env, box, 32, 21, 2, 3)
    refuse(box, first)
    for _, field in ipairs({ '032:2:21:2', '19:2:21:2', '32:2:21:2:0', '32:4:21:2', '32:2:21:3' }) do
        box.values['df.in'] = first.ticket
        deliver(env, box, 32, 21, 2, 3)
        box.values['df.field'] = field
        refuse(box, first)
    end
    box.values['df.in'] = first.ticket
    deliver(env, box, 32, 21, 2, 3)
    box.returned = false -- a save and two correct packets never prove a native return
    refuse(box, first)
    box.values['df.in'] = first.ticket
    deliver(env, box, 32, 21, 2, 3)
    box.values['df.in'] = first.ticket -- was not consumed
    refuse(box, first)
    box.returned, box.stuck = true, true
    refuse(box, first)
    box.returned, box.bad = false, 'df.prior'
    refuse(box, first)
    box.bad = nil
    refuse(box, nil)
    box.vm = 4294967296
    refuse(box, first)
    box.vm = 1
    box.locked = 'df.oldEnd'
    box.values = { ['df.in'] = first.ticket, ['df.oldEnd'] = 'retained', ['df.end'] = 'stale' }
    confirm(not frame(env, box.api, nil, false))
    confirm(not box.values['df.in'] and not box.values['df.end'] and box.values['df.oldEnd'] == 'retained')
    box.locked = nil
    refuse(box, first)
    for _, alter in ipairs({
        function(s)
            s.prior.root.slots.carry.data.report.rows[3] = '3|B|F1|011|0|90|400|270|719|800#'
        end,
        function(s)
            s.ticket = first.ticket
        end,
        function(s)
            s.prior.last = s.prior.first
        end,
        function(s)
            s.prior.root.slots.carry.disabled = true
        end,
        function(s)
            s.extra = true
        end,
        function(s)
            s.prior.field = '32:2:28:1'
        end,
    }) do
        local changed = env.rt.util.copy(held)
        alter(changed)
        refuse(box, changed)
    end
end

-- A missed covered battle can leave exactly the same mailbox as an unrelated
-- one. Only the *next* live field can disambiguate: exercise the real gate.
local function revisit(confirm, env, survey, box, state, count)
    local facts = {
        region = 19,
        depth = 2,
        age = 31,
        previous = count,
        fresh = true,
        campaign = true,
        confirmed = true,
        year = 1916,
        instance = state.prior.root.slots.carry.data.report.instance,
        attacker = env.depthData.routes[19].attacker,
        defender = env.depthData.routes[19].defender,
    }
    local last
    box.api.Log = function(_, message)
        last = message
        return true
    end
    local begin = survey.open(env, {
        link = box.api,
        field = function()
            return facts
        end,
        census = function(field)
            local live = env.rt.util.copy(state.prior.root.slots.carry.data.report)
            live.previous, live.age = field.previous, field.age
            return live
        end,
    })
    confirm(not next(box.values))
    if count == 1 then
        confirm(begin and last == 'Field native ' .. state.ticket .. ' matched 4 healed 0', last)
    else
        confirm(not begin and last == 'Field skipped deployment: unrelated visit', last)
    end
end

local function unanswered(confirm, env, frame, survey)
    local box = mailbox()
    local first = assert(frame(env, box.api, nil, false))
    deliver(env, box, 19, 28, 0, 4)
    local saved = assert(frame(env, box.api, first, true))
    local held = saved.prior.root.slots.carry.data.report
    for n = 1, 2 do
        box.returned, box.vm = true, 31 + n
        local nextSave, why, phase = frame(env, box.api, saved, true)
        confirm(nextSave and not why and phase == 'unanswered' and not box.returned)
        confirm(nextSave.ticket ~= saved.ticket and nextSave.ticket == box.values['df.in'])
        confirm(nextSave.prior.field == '19:2:28:0' and nextSave.prior.root ~= saved.prior.root)
        confirm(nextSave.prior.root.slots.carry.data.report.rows[3] == held.rows[3])
        saved = nextSave
    end
    revisit(confirm, env, survey, box, saved, 1)
    -- Same ungraded record on cold load. Count 2 means we missed a battle
    -- on this front; identical works alone still must not earn a comparison.
    local cold = mailbox()
    local loaded = assert(frame(env, cold.api, saved, true))
    revisit(confirm, env, survey, cold, loaded, 2)
end

local function partial(confirm, env, frame, held)
    local function reject(alter)
        local box = mailbox()
        local saved = assert(frame(env, box.api, held, true))
        box.returned = true
        alter(box, saved)
        confirm(not frame(env, box.api, saved, true) and not next(box.values))
    end
    for _, key in ipairs({ 'df.in', 'df.prior', 'df.oldBegin', 'df.oldEnd' }) do
        reject(function(box)
            box.values[key] = nil
        end)
        reject(function(box)
            box.values[key] = box.values[key] .. ' '
        end)
    end
    for _, key in ipairs({ 'df.field', 'df.begin', 'df.end' }) do
        reject(function(box)
            box.values[key] = 'unexpected output'
        end)
    end
    reject(function(box)
        box.returned = false -- exact inputs alone cannot prove return
    end)
    reject(function(box)
        box.bad = 'df.oldEnd'
    end)
    reject(function(box)
        box.api.Consume_Tactical_Return = function()
            box.returned = false
            return true, 'ambiguous'
        end
    end)
    reject(function(_, saved)
        saved.prior.first = saved.prior.last
    end)
end

-- All five mapped fields, including a shared physical leaf under two
-- destinations. Exercise real Store and Carry bounds, not just tiny works.
local function archive(confirm, env, frame)
    local box = mailbox()
    local state = assert(frame(env, box.api, { version = 1, ticket = 'DF_31_1' }, true))
    for i, target in ipairs({ { 32, 1 }, { 32, 2 }, { 19, 2 }, { 19, 3 }, { 32, 3 } }) do
        deliver(env, box, target[1], 16 + i, i - 1, 192, target[2])
        state = assert(frame(env, box.api, state, true))
        confirm(state.version == 2 and not state.older[target[1] .. ':' .. target[2]])
    end
    local cold = mailbox()
    local restored = assert(frame(env, cold.api, state, true))
    confirm(cold.values['df.prior'] == '32:3:21:4')
    for _, key in ipairs({ '32:1', '32:2', '19:2', '19:3' }) do
        local item = restored.older[key]
        confirm(item.root ~= state.older[key].root and item.first ~= state.older[key].first)
        confirm(item.root.slots.carry.data.report.count == 192)
    end
    deliver(env, cold, 19, 22, 5, 3, 2)
    local latest = assert(frame(env, cold.api, restored, true))
    confirm(latest.prior.field == '19:2:22:5' and not latest.older['19:2'])
    confirm(latest.older['32:3'].field == '32:3:21:4')
    for _, entry in ipairs({
        { key = '19:2', value = latest.prior }, -- duplicate
        { key = '32:2', value = latest.older['32:2'], ticket = 'DF_31_2' }, -- too few visits
    }) do
        local invalid = {
            version = 2,
            ticket = entry.ticket or latest.ticket,
            older = { [entry.key] = entry.value },
            prior = latest.prior,
        }
        confirm(not frame(env, mailbox().api, invalid, true, true))
    end
    latest.older['32:4'] = latest.prior -- exceeds the sparse maps, even in tolerant mode
    confirm(not frame(env, mailbox().api, latest, true, true))
    latest.older['32:4'] = nil
    local broken = latest.older['19:3']
    broken.root.slots.carry.data.report.rows[1] = string.rep('x', 130)
    local log, notes = env.rt.log, {}
    env.rt.log = {
        ignored = function(_, why)
            notes[#notes + 1] = why
        end,
    }
    confirm(not frame(env, mailbox().api, latest, true))
    local kept = assert(frame(env, mailbox().api, latest, true, true))
    env.rt.log = log
    confirm(not kept.older['19:3'] and kept.older['32:1'] and kept.older['32:2'] and kept.older['32:3'])
    confirm(
        kept.prior.field == latest.prior.field
            and notes[#notes]:find('older field: unsafe save string', 1, true)
    )
    confirm(assert(frame(env, mailbox().api, restored, true)).older['19:3'])
end

local function deliver_split(env, box, region, depth, age, previous)
    local ticket = assert(box.values['df.in'], 'missing campaign ticket')
    local map = assert(env.depth.field(env.depthData, region, depth, age, previous))
    local carry, util = env.carry, env.rt.util
    local data = carry.battle(env.carryData, map, age, previous, util)
    local rows = {
        carry.row(1, 'H', 'F1', '001', false, map.homeX, map.homeY, 90, 2000, 2000) .. '#',
        carry.row(2, 'H', 'F2', '001', false, map.awayX, map.awayY, 90, 2000, 2000) .. '#',
    }
    for i = 3, 175 do
        local edges = {}
        if i > 3 then
            edges[#edges + 1] = '0:' .. (i - 1) .. ':1'
        end
        if i < 175 then
            edges[#edges + 1] = '1:' .. (i + 1) .. ':0'
        end
        rows[i] = carry.row(
            i,
            'A01',
            'F1',
            '011',
            false,
            -9500.123456789 + i * 95.3333333333333,
            -4200.8765432109 + (i % 9) * 750.111111111111,
            329.022003173828125,
            512.3333333333334,
            800
        ) .. '#' .. table.concat(edges, ',')
    end
    local report = {
        instance = map.instance,
        region = region,
        depth = depth,
        age = age,
        previous = previous,
        count = #rows,
        rows = rows,
    }
    local raw_begin = carry.encode(report, ticket, data, util)
    local b1, b2 = carry.split(raw_begin)
    assert(b2 ~= nil and #b1 == 16384 and #b2 > 0, 'expected split chunk')
    box.returned = true
    box.values = {
        ['df.field'] = table.concat({ region, depth, age, previous }, ':'),
        ['df.begin'] = b1,
        ['df.begin.2'] = b2,
        ['df.end'] = b1,
        ['df.end.2'] = b2,
    }
    return report
end

local function split_chunk_faults(confirm, env, frame, survey, s2, first)
    -- Orphaned df.oldBegin.2 in Survey.open must still drain every input key so watching degrades to 'gap'.
    local orphan = mailbox()
    local s3 = assert(frame(env, orphan.api, s2, true))
    orphan.values['df.oldBegin'] = nil
    orphan.api.Log = function()
        return true
    end
    local begin_bad = survey.open(env, {
        link = orphan.api,
        field = function()
            error('should fail during consume')
        end,
        census = function()
            error('unused')
        end,
    })
    confirm(begin_bad == nil and not next(orphan.values))
    orphan.returned = true
    local gapped, _, gphase = frame(env, orphan.api, s3, true, true)
    confirm(gapped and gphase == 'gap')
    -- Stray packet_inputs (.2) on prior-less return must be rejected by returnedPair.
    local dirty = mailbox()
    dirty.returned = true
    dirty.values['df.in'] = first.ticket
    dirty.values['df.oldBegin.2'] = 'stray'
    confirm(not frame(env, dirty.api, first, true, true) and not next(dirty.values))
end

local function verify_split_survey(confirm, env, survey, box)
    box.api.Log = function()
        return true
    end
    local begin_ok, cand = survey.open(env, {
        link = box.api,
        field = function()
            return {
                region = 32,
                depth = 3,
                age = 22,
                previous = 0,
                fresh = true,
                campaign = true,
                confirmed = true,
                year = 1916,
                instance = env.depth.field(env.depthData, 32, 3, 22, 0).instance,
                attacker = env.depthData.routes[32].attacker,
                defender = env.depthData.routes[32].defender,
            }
        end,
        census = function()
            error('unused on different field')
        end,
    })
    confirm(begin_ok and cand and cand.earlier)
    confirm(cand.earlier.field.depth == 1 and not next(box.values))
end

local function split_chunk_handoffs(confirm, env, frame, survey, offer, first)
    local box = mailbox()
    local s0 = assert(frame(env, box.api, first, true))
    local rep1 = deliver_split(env, box, 32, 1, 20, 0)
    local s1, _, p1 = frame(env, box.api, s0, true)
    confirm(s1 and p1 == 'return' and box.values['df.oldBegin.2'] and box.values['df.oldEnd.2'])
    -- Stray df.before.2 when earlier == nil must be rejected by offer/exact.
    box.values['df.before.2'] = 'orphan'
    confirm(not pcall(offer, env, box.api, s1))
    box.values['df.before.2'] = nil
    confirm(offer(env, box.api, s1))
    -- Second consecutive depth carries both prior (.2) and earlier (df.before.2/df.after.2).
    local rep2 = deliver_split(env, box, 32, 2, 21, 1)
    local s2, _, p2 = frame(env, box.api, s1, true)
    confirm(s2 and p2 == 'return' and box.values['df.oldBegin.2'] and box.values['df.before.2'])
    confirm(box.values['df.oldEnd.2'] and box.values['df.after.2'])
    local f2, _, earlier = offer(env, box.api, s2)
    confirm(f2 and earlier and earlier.field.depth == 1)
    confirm(rep1.count == 175 and rep2.count == 175)
    -- Survey.open consumes valid split .2 inputs cleanly on a different field and returns a detached nomination.
    verify_split_survey(confirm, env, survey, box)
    split_chunk_faults(confirm, env, frame, survey, s2, first)
end

local function test(confirm, fixture, source)
    local carry, defaults, rt, lib = fixture.mechanic('carry', source)
    local frame = lib('Settlement').frame
    local env = {
        rt = rt,
        carry = carry,
        carryData = defaults,
        depth = lib('Mechanics/depth'),
        depthData = lib('Mechanics/depthData'),
    }
    local box = mailbox()
    box.values['df.end'] = 'old campaign'
    box.values.other = 'unrelated'
    confirm(not frame(env, box.api, nil, false) and box.calls == 0 and not next(box.reads))
    rt.config.enabled = true
    local first, _, fresh = frame(env, box.api, nil, false)
    confirm(first and fresh == 'fresh')
    confirm(first.ticket == 'DF_31_1' and not box.values['df.end'] and box.values.other == 'unrelated')
    deliver(env, box, 32, 25, 0, 3, 1)
    local opening, _, received = frame(env, box.api, first, true)
    confirm(opening and received == 'return')
    local loaded, _, resumed = frame(env, mailbox().api, opening, true)
    confirm(loaded and resumed == 'load')
    confirm(opening.prior.field == '32:1:25:0')
    local held = cycle(confirm, env, frame, 32, first)
    cycle(confirm, env, frame, 19, first)
    for _, key in ipairs({ 'df.prior', 'df.oldBegin', 'df.oldEnd' }) do
        for _, consumed in ipairs({ false, true }) do
            local dirty = mailbox()
            dirty.returned, dirty.values[key] = true, 'partial'
            if not consumed then
                dirty.values['df.in'] = first.ticket
            end
            confirm(not frame(env, dirty.api, first, true, true) and not next(dirty.values))
        end
    end
    archive(confirm, env, frame)
    guards(confirm, env, frame, first)
    faults(confirm, env, frame, first, held)
    unanswered(confirm, env, frame, lib('Survey'))
    partial(confirm, env, frame, held)
    split_chunk_handoffs(confirm, env, frame, lib('Survey'), lib('Settlement').offer, first)
    return { mailbox = mailbox, deliver = deliver, env = env }
end

return test, mailbox, deliver
