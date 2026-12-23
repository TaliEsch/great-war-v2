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

---@param fetch fun(name: string): any
---@param name 'salvage'|'offset'|'carry'|'parapet'|'entrench'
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
        modules = { { rule = fetch(key), data = cfg } },
    }
    runtime.config = runtime.util.copy(runtime.config)
    assert(runtime.config.effects == false and runtime.config.receipt == false, 'unsafe config')
    runtime.config.enabled = true
    return runtime, runtime.store.start(runtime, 0), cfg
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
    verify(cfg, may, ticket, saved)
    local second, tag = rule.second(cfg, util), ticket .. '_B'
    item.data = second
    local function absent(key)
        local value, err = link.KV_Get(key)
        assert(not err and value == nil, 'stale crossing')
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
        return stars()
    end
    local function settle()
        assert(not saved.june, 'duplicate settlement')
        local first = link.KV_Get('c3.start')
        assert(link.KV_Clear() == true, 'uncleared line')
        local current = runtime.store.start(runtime, 0)
        local opening = rule.decode(first, tag, second, util)
        local report = rule.decode(packet, tag, second, util)
        runtime.core.dispatch(runtime, current, {
            kind = 'carry_return',
            round = 0,
            confirmed = true,
            payload = report,
            opening = opening,
        })
        local slot = current.slots.carry
        assert(not slot.disabled, 'rejected line')
        local entry = { root = current }
        entry.before, entry.after = rule.stamps(slot.data, tag, second, util)
        local start, finish = verify(second, slot.data, tag, entry)
        assert(first == start and packet == finish, 'changed at return')
        assert(link.Log('INFO', 'M3 saved ' .. tag) == true, 'missing archive')
        return { root = root, ticket = ticket, before = saved.before, after = saved.after, june = entry }
    end
    if returned == true then
        return settle()
    end
    assert(returned == false and saved.june, 'not a manual reload')
    absent('c2.out')
    absent('c3.start')
    assert(link.KV_Clear() == true, 'bad bridge')
    local current = runtime.store.start(runtime, 0, saved.june.root, true)
    local slot = current.slots.carry
    assert(not slot.disabled, 'missing line')
    local first, last = verify(second, slot.data, tag, saved.june)
    assert(link.Log('INFO', 'M3 matched ' .. tag) == true, 'missing match')
    onward(link, tag, first, last)
    -- Neither another battle nor another save of this VM can stage this pair.
    return { root = root, ticket = ticket, june = { root = current } }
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
