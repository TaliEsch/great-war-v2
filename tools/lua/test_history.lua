-- Plain per-save payload only. No live campaign, game serializer or campaign entry here.
local function setup(fixture, source)
    local rule, data, rt, lib = fixture.mechanic('carry', source)
    rt.config.enabled = true
    local env = {
        rt = rt,
        carry = rule,
        carryData = data,
        depth = lib('Mechanics/depth'),
        depthData = lib('Mechanics/depthData'),
        history = lib('Mechanics/history'),
        historyData = lib('Mechanics/historyData'),
    }
    local history = lib('FieldLedger')
    local function open(saved, campaign)
        return history.open(env, campaign or 'front', saved, saved ~= nil)
    end
    return env, open, history, lib
end

local function facts(e, region, result, stars, after)
    local route = e.depthData.routes[region]
    local before = {
        source = route.source,
        dest = region,
        attacker = route.attacker,
        defender = route.defender,
        origin = 3,
        originMaximum = route.originMaximum,
        stars = stars,
        maximum = route.maximum,
    }
    local settled = e.rt.util.copy(before)
    settled.stars = after
    if stars == 1 and after == route.maximum then
        settled.defender = route.attacker
    end
    return {
        result = result,
        continuous = true,
        confirmed = true,
        year = route.year,
        before = before,
        settled = settled,
    }
end

local function packet(e, region, stars, age, previous, count)
    local site = assert(e.depth.field(e.depthData, region, 5 - stars, age, previous))
    local rows = {
        e.carry.row(13, 'H', 'F1', '001', false, site.homeX, site.homeY, 90, 2000, 2000) .. '#',
        e.carry.row(14, 'H', 'F2', '001', false, site.awayX, site.awayY, 90, 2000, 2000) .. '#',
    }
    for i = 3, count do
        rows[i] = e.carry.row(100 + i, 'B', 'F2', '001', false, i * 20, 200, 90, 800, 800) .. '#'
    end
    local opening = {
        instance = site.instance,
        region = region,
        depth = site.depth,
        age = age,
        previous = previous,
        count = count,
        rows = rows,
    }
    local report = e.rt.util.copy(opening)
    report.rows[3] = '103|B|F2|011|0|60|200|90|317.5|800#'
    return { opening = opening, report = report }
end

local function advance(confirm, e, open)
    local session = assert(open())
    for i, region in ipairs({ 32, 19 }) do
        local start = 3 * i - 2
        local first = packet(e, region, 3, 23, 0, 192)
        confirm(session.record(start, 23, 0, facts(e, region, 'battle', 3, 2), first))
        first.report.rows[3] = 'not saved'
        local pushed = session.read(region, 2)
        confirm(pushed.latest.holder == pushed.latest.before.attacker)
        confirm(pushed.pair.report.rows[3]:find('317.5', 1, true))
        confirm(
            session.record(start + 1, 23, 1, facts(e, region, 'battle', 2, 2), packet(e, region, 2, 23, 1, 192))
        )
        session = assert(open(session.save()))
        confirm(session.record(start + 2, 23, nil, facts(e, region, 'quiet', 2, 3)))
        local old = session.read(region, 2)
        confirm(old.latest.holder == old.latest.before.defender and old.latest.lower == 2)
        confirm(old.battle.ticket == 'front_' .. start and old.latest.ticket == 'front_' .. (start + 2))
    end
    local auto, manual = session.save(), session.save()
    confirm(not pcall(e.rt.util.copy, manual)) -- Four independent full-size packets exceed a single root budget.
    confirm(not open(auto, 'other_campaign'))
    auto.index.slots.history.data.entries.R19D2.latest.holder = 'other side'
    confirm(not open(auto))
    local hot = assert(open(manual))
    local read = hot.read(32, 2)
    read.pair.report.rows[3], read.latest.before.dest = '', 0
    local hold = hot.read(32, 2)
    confirm(hold.pair.report.rows[3] ~= '' and hold.latest.before.dest == 32)
    confirm(hot.record(7, 24, nil, facts(e, 32, 'auto', 3, 2)))
    hot = assert(open(hot.save()))
    local pushed = hot.read(32, 2)
    confirm(pushed.battle.seq == 1 and pushed.latest.seq == 7 and pushed.latest.lower == 2)
    confirm(pushed.latest.holder == pushed.battle.holder and not pushed.latest.previous)
    confirm(hot.record(8, 24, 2, facts(e, 32, 'battle', 2, 2), packet(e, 32, 2, 24, 2, 3)))
    local cold = assert(open(hot.save()))
    local fresh = cold.read(32, 3)
    confirm(fresh.battle.seq == 8 and fresh.pair.opening.count == 3 and fresh.latest.ticket == 'front_8')
    confirm(cold.read(19, 3).pair.opening.count == 192 and cold.read(32, 2).pair.opening.count == 192)
    confirm(open(manual).read(32, 3).battle.seq == 2) -- Older manual save has its own timeline.
    return manual
end

local function tamper(confirm, open, manual)
    local function reject(edit)
        local bad = assert(open(manual)).save()
        local index = bad.index.slots.history.data
        edit(bad, index, index.entries.R32D2)
        local loaded, why = open(bad)
        confirm(not loaded and type(why) == 'string')
    end
    reject(function(save)
        save.fields.R32D2 = nil
    end)
    reject(function(save)
        save.fields.extra = save.fields.R32D2
    end)
    reject(function(save)
        save.fields.R32D2.slots.carry.data.report.rows[3] = '103|B|F2|011|0|60|200|90|315.5|800#'
    end)
    reject(function(save)
        save.fields.R32D2 = save.fields.R19D3
    end)
    reject(function(save)
        save.fields.R32D2.slots.carry.disabled = true
    end)
    reject(function(save)
        save.index.slots.history.data = {}
    end)
    reject(function(_, index)
        index.seq = 7
    end)
    reject(function(_, index)
        index.entries.R32D2 = nil
    end)
    reject(function(_, _, entry)
        entry.older.ticket = entry.latest.ticket
    end)
    reject(function(_, _, entry)
        entry.latest.before.stars = 1
    end)
    reject(function(_, _, entry)
        entry.latest.continuous = false
    end)
    reject(function(_, _, entry)
        entry.latest.lower = 3
    end)
    reject(function(_, _, entry)
        entry.first = entry.last
    end)
end

local function blocked(confirm, e, open, manual)
    local function reject(...)
        local session = assert(open(manual))
        local ok, why = session.record(...)
        confirm(not ok and type(why) == 'string')
        confirm(not session.read(19, 2) and not session.save())
        confirm(not session.record(7, 24, nil, facts(e, 32, 'auto', 3, 3)))
    end
    local hold = facts(e, 32, 'battle', 3, 3)
    for _, n in ipairs({ 1, 3 }) do
        reject(7, 24, n, hold, packet(e, 32, 3, 24, n, 3))
    end
    reject(7, 24, 2, hold)
    reject(7, 24, 2, hold, packet(e, 32, 3, 24, 2, 193))
    local auto = facts(e, 32, 'auto', 3, 3)
    reject(7, 24, nil, auto, packet(e, 32, 3, 24, 2, 3))
    reject(7, 24, 2, auto)
    reject(6, 24, nil, auto)
    reject(8, 24, nil, auto)
    reject(7, 22, nil, auto)
    reject(7, 24, nil, facts(e, 32, 'auto', 2, 2))
    reject(7, 24, nil, facts(e, 19, 'auto', 4, 3))
    auto.continuous = false
    reject(7, 24, nil, auto)
end

local function interleaved(confirm, e, open)
    local s = assert(open())
    confirm(s.record(1, 25, nil, facts(e, 32, 'auto', 4, 3)))
    confirm(s.record(2, 25, nil, facts(e, 19, 'auto', 3, 2)))
    confirm(s.record(3, 25, nil, facts(e, 32, 'auto', 3, 2)))
    confirm(s.record(4, 25, 3, facts(e, 32, 'battle', 2, 2), packet(e, 32, 2, 25, 3, 3)))
    confirm(open(s.save()))
    local function reject(edit)
        local index = s.save().index.slots.history.data
        local cfg = e.rt.util.copy(e.historyData)
        cfg.campaign = 'front'
        edit(index.entries.R32D1.latest, index.entries.R32D2.latest, index.entries.R32D3.latest)
        confirm(e.history.valid(index, cfg, 0, e.rt.util) == false)
    end
    reject(function(first)
        first.lower = 3
    end)
    reject(function(_, middle)
        middle.lower = 3
    end)
    reject(function(first)
        first.settled.stars = 4
    end)
    reject(function(first)
        first.before = nil
    end)
    reject(function(first)
        first.settled = 'missing'
    end)
    reject(function(first)
        first.before.dest = false
    end)
    local t = assert(open())
    confirm(t.record(1, 25, 1, facts(e, 32, 'battle', 3, 2), packet(e, 32, 3, 25, 1, 3)))
    confirm(t.record(2, 25, nil, facts(e, 19, 'auto', 3, 2)))
    confirm(t.record(3, 25, 2, facts(e, 32, 'battle', 2, 2), packet(e, 32, 2, 25, 2, 3)))
    local bad = t.save().index.slots.history.data
    bad.entries.R32D3.latest.previous = 3
    confirm(not e.history.valid(bad, { campaign = 'front', limit = 8 }, 0, e.rt.util))
end

return function(confirm, fixture, source)
    local env, open, history, lib = setup(fixture, source)
    confirm(not open(nil, 'unsafe ticket'))
    confirm(not history.open(env, 'front', nil, true))
    local manual = advance(confirm, env, open)
    tamper(confirm, open, manual)
    blocked(confirm, env, open, manual)
    interleaved(confirm, env, open)
    for _, region in ipairs({ 19, 32 }) do
        local s = assert(open(open().save()))
        confirm(not s.read(region, 2))
        confirm(s.record(1, 25, nil, facts(env, region, 'auto', 2, 1)))
        confirm(s.record(2, 26, 5, facts(env, region, 'battle', 1, 4)))
        s = assert(open(s.save()))
        local capture = s.read(region)
        confirm(capture.latest.holder == capture.latest.before.attacker and not capture.pair)
        local old = s.read(region, 3)
        confirm(old.latest.lower == false and not old.battle and not old.pair)
        confirm(not s.record(3, 27, nil, facts(env, region, 'auto', 4, 3)))
    end
    -- Same ledger and copy limits with the entire player catalogue in memory.
    env.depthData = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    local ledger = assert(open())
    confirm(ledger.record(1, 25, nil, facts(env, 37, 'auto', 3, 2)))
    confirm(ledger.record(2, 25, nil, facts(env, 19, 'auto', 3, 2)))
    local loaded = assert(open(ledger.save()))
    confirm(loaded.read(37, 1).latest.before.dest == 37)
    confirm(loaded.read(19, 2).latest.before.dest == 19)
end,
    setup,
    facts
