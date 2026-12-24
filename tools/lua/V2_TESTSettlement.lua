-- Shared TEST settlement readings and single-rule bootstrap. No host globals.
local settlement = {}
local list = 'designerTextListBox'
function settlement.show(server, phase, misc, prefix, text)
    -- Fixed statuses and bounded numbers only. No engine error strings or format tokens.
    pcall(server.Console_Log, prefix .. text)
    local row = phase.Bonus_01.Obj
    if row == list .. 'row1' then
        misc.ListBoxText_Set_Text(list, row, text, false)
    end
end

-- Ephemeral adapter only, never stored in a campaign root or rule data.
local function prepare(runtime, fetch)
    local cfg = runtime.modules[1].data
    if cfg.ornes or cfg.verdun then
        runtime.crossing = fetch('MapScripts.V2_TESTCrossing')
    end
    return runtime
end

---@param fetch fun(name: string): any
---@param key string
---@return V2Rule
local function load_rule(fetch, key)
    if key ~= 'V2.Mechanics.carry' then
        return fetch(key)
    end
    ---@type V2CarryRule
    local carry = fetch(key)
    local advance = fetch('V2.Mechanics.V2_Carry_Advance')
    local recovery = fetch('V2.Mechanics.V2_Carry_Return')
    return carry.with_drills(advance, recovery)
end

---@param fetch fun(name: string): any
---@param name 'salvage'|'offset'|'carry'|'parapet'|'entrench'|'craters'
function settlement.start(fetch, name)
    local key = 'V2.Mechanics.' .. name
    local cfg = fetch(key .. 'Data')
    ---@type V2Runtime
    local runtime = {
        config = fetch('V2.Config'),
        core = fetch('V2.Core'),
        hooks = fetch('V2.Hooks'),
        store = fetch('V2.Store'),
        log = fetch('V2.Log'),
        util = fetch('V2.Util'),
        modules = { { rule = load_rule(fetch, key), data = cfg } },
    }
    runtime.config = runtime.util.copy(runtime.config)
    assert(runtime.config.effects == false and runtime.config.receipt == false, 'unsafe config')
    runtime.config.enabled = true
    return prepare(runtime, fetch), runtime.store.start(runtime, 0), cfg
end

function settlement.empty(link, key)
    local value, err = link.KV_Get(key)
    assert(not err and value == nil, 'stale crossing')
end

function settlement.verdun(link, runtime, ticket, original, text)
    for key, value in pairs({ ['c3.first'] = original, ['c3.last'] = text }) do
        assert(link.KV_Set(key, value) == true and link.KV_Get(key) == value, 'lost German report')
    end
    assert(
        link.KV_Set('c3.ticket', ticket) == true and link.KV_Get('c3.ticket') == ticket,
        'lost German ticket'
    )
    runtime.crossing(link, ticket, 'GERMAN')
    assert(link.Log('INFO', 'M4 requested Bezonvaux ' .. ticket) == true, 'missing German request')
end

-- Both restart shortcuts bind each independently observed closing AND
-- opening packet, in addition to re-encoding every saved row.
function settlement.source(saved, june, ticket, july)
    assert(ticket == 'R32_2', 'wrong June ticket')
    local function recorded(entry, a, b)
        assert(entry.before:sub(-#a) == a and entry.after:sub(-#b) == b, 'wrong source rows')
    end
    recorded(saved, ':146:12310:1996064666', ':146:12312:1359850591')
    recorded(june, ':41:3306:2065884094', ':41:3306:263922407')
    if july then
        recorded(july, ':8:562:1326362746', ':8:564:1084357675')
    end
end

-- The first campaign return already saved the old network. Never reconstruct
-- June from the subset that crossed in May. Both complete pairs must survive
-- the same save. A manual load consumes its copy of the staging permission.
function settlement.resume(link, onward, receipt, runtime, root, saved, returned, packet)
    local item, util = runtime.modules[1], runtime.util
    local rule, cfg = item.rule, item.data
    local ticket = saved.ticket
    local may = root.slots.carry.data
    local function verify(field, data, tag, entry)
        local before, after = rule.stamps(data, tag, field, util)
        assert(entry.before == before and entry.after == after, 'changed archive')
        local first = rule.encode(data.opening, tag, field, util)
        local last = rule.encode(data.report, tag, field, util)
        receipt('M3 opening ' .. field.depth, first, data.opening.rows)
        receipt('M3 closing ' .. field.depth, last, data.report.rows)
        return first, last
    end
    local oldFirst, oldLast = verify(cfg, may, ticket, saved)
    local function next_field()
        if cfg.remember then
            return rule.receiving(cfg, util)
        end
        return rule.second(cfg, util)
    end
    local second, tag = next_field(), ticket .. '_B'
    item.data = second
    local function absent(key)
        settlement.empty(link, key)
    end
    for _, key in ipairs({ 'c2.in', 'c3.first', 'c3.last', 'c3.paint', 'c3.ticket' }) do
        absent(key)
    end
    local function stars()
        assert(not saved.june, 'ambiguous rejection')
        absent('c3.start')
        local status = returned and 'M3 stars only ' or 'M3 stars loaded '
        if returned then
            assert(not saved.rejected, 'duplicate rejection')
        else
            assert(returned == false and saved.rejected == tag, 'missing rejection')
            absent('c2.out')
        end
        assert(link.KV_Clear() == true, 'stale rejection')
        assert(link.Log('INFO', status .. tag) == true, 'lost rejection')
        -- No June packet, no staging request. Consume the stamps on reload.
        local entry = { root = root, ticket = ticket, rejected = tag }
        if returned then
            entry.before, entry.after = saved.before, saved.after
        end
        return entry
    end
    if saved.rejected or returned == true and packet == 'rejected ' .. tag then
        assert(not cfg.ornes and not cfg.remember, 'incomplete June')
        return stars()
    end
    local function archive(field, label, old)
        item.data = field
        local current, first
        if old then
            current = runtime.store.start(runtime, 0, old.root, true)
        else
            assert(returned == true, 'missing archive')
            first = link.KV_Get('c3.start')
            assert(link.KV_Clear() == true, 'uncleared line')
            current = runtime.store.start(runtime, 0)
            runtime.core.dispatch(runtime, current, {
                kind = 'carry_return',
                round = 0,
                confirmed = true,
                payload = rule.decode(packet, label, field, util),
                opening = rule.decode(first, label, field, util),
            })
        end
        local slot = current.slots.carry
        assert(not slot.disabled, 'rejected line')
        local entry = { root = current }
        entry.before, entry.after = rule.stamps(slot.data, label, field, util)
        local start, finish = verify(field, slot.data, label, old or entry)
        if not old then
            assert(first == start and packet == finish, 'changed at return')
            assert(link.Log('INFO', 'M3 saved ' .. label) == true, 'missing archive')
        end
        return entry, start, finish
    end
    absent('m3.open')
    absent('m3.close')
    local function arriving()
        local july = cfg.ornes and saved.crossing == tag and saved.june
        if returned == false then
            absent('c2.out')
            absent('c3.start')
            assert(saved.june and not saved.crossing and link.KV_Clear() == true, 'bad reload')
        else
            assert(returned == true and not saved.july and (not saved.june or july), 'duplicate settlement')
        end
        return july
    end
    local july = arriving()
    local june, first, last = archive(second, tag, saved.june)
    local result = { root = root, ticket = ticket, before = saved.before, after = saved.after, june = june }
    local function stage(key, value)
        assert(link.KV_Set(key, value) == true and link.KV_Get(key) == value, 'failed staging')
    end
    local function next_visit(a, b)
        if cfg.remember then
            -- A hold is not a crossing. Stage both pairs for the read-only comparison;
            -- never suppress native recreation. Publish the one-use ticket last.
            assert(not onward and returned == false, 'unexpected crossing')
            for _, key in ipairs({ 'hold.first', 'hold.last', 'hold.ticket' }) do
                absent(key)
            end
            stage('hold.first', oldFirst)
            stage('hold.last', oldLast)
            stage('c3.first', a)
            stage('c3.last', b)
            stage('hold.ticket', tag)
            assert(link.Log('INFO', 'Occupation native hold ' .. tag) == true, 'lost hold')
        else
            onward(link, tag, first, b)
        end
    end
    local function matched(label)
        assert(link.Log('INFO', 'M3 matched ' .. label) == true, 'missing match')
    end
    if cfg.ornes then
        local prior = june.root.slots.carry.data
        if july or saved.july then
            local label = ticket .. '_C'
            local entry, start, finish = archive(rule.third(second, util), label, saved.july)
            result.july = entry
            rule.retreat(prior, entry.root.slots.carry.data, second, util)
            if returned then
                return result
            end
            if cfg.turning then
                settlement.source(saved, june, ticket, entry)
            end
            matched(label)
            stage('m3.open', start)
            stage('m3.close', finish)
        else
            if not returned then
                assert(not cfg.turning, 'missing July')
                settlement.source(saved, june, ticket)
                matched(tag)
            end
            rule.advance(prior, second, util)
            stage('c3.first', first)
            stage('c3.last', last)
            stage('c3.ticket', tag)
            runtime.crossing(link, tag)
            result.crossing = tag
            return result
        end
    elseif returned then
        return result
    else
        matched(tag)
    end
    next_visit(first, last)
    -- Drop the stamps. No duplicate staging from this VM or another save of it.
    result.before, result.after = nil, nil
    june.before, june.after = nil, nil
    if result.july then
        result.july.before, result.july.after = nil, nil
    end
    return result
end

function settlement.observe(read, cfg)
    local target, key, sample
    local result = read(cfg.x, cfg.y, false, function(ref, id, data)
        target, key, sample = ref, id, data
    end)
    return target, key, sample, result
end

-- Properties that neither an ownership request nor a Y offset should change.
function settlement.same_work(before, after)
    return after
        and before.x == after.x
        and before.tag == after.tag
        and before.angle == after.angle
        and before.flags == after.flags
        and before.companies == after.companies
end

-- Wrap before stock captures its timer callback. Consume the one opportunity
-- before any host call; never replace stock scoring, even on observer failure.
function settlement.once(stock, show, failure)
    local pending, spent
    local function arm(attempt)
        if not spent and not pending then
            pending = attempt
        end
    end
    local function complete(...)
        local attempt = pending
        pending, spent = nil, true
        if attempt then
            local ok, status = pcall(attempt)
            pcall(show, ok and status or failure)
        end
        return stock(...)
    end
    return complete, arm
end

return settlement
