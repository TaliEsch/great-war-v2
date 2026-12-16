-- Synthetic facts only. No subscription, timer, private data or tactical VM.
local _, confirm, fixture = dofile('tools/lua/harness.lua')
local rule, defaults, rt, lib = fixture.mechanic('orders')
confirm(
    defaults.enabled == false
        and not rt.config.enabled
        and not rt.config.effects
        and not rt.core.operations.orders_row
)
confirm(not debug.getupvalue(rule.valid, 1) and not debug.getupvalue(rule.step, 1))
local cfg = rt.util.copy(defaults)
rt.modules = { { rule = rule, data = cfg } }
rt.config.enabled = true -- needed to create a private Store, not enough to enable the rule
local allies, central = 'Faction1_Strategic', 'Faction2_Strategic'
local verdun, thionville, metz = 'STRATEGIC_REGION_19', 'STRATEGIC_REGION_32', 'STRATEGIC_REGION_20'
local base = 'FAR_20x25_MAP_02_000_ALLIED'
local root, side, enemy, source, dest, away, field, rows
local runs, events, refused, reloads, rejected, branches = 0, 0, 0, 0, 0, 0
local function state()
    return root.slots.orders.data
end
local function check(phase, target)
    confirm(state().phase == phase and state().target == target and not root.slots.orders.disabled)
    if phase == 'holding' or phase == 'armed' then
        confirm(state().side == side and state().id == 51)
    end
end
local function fresh(reverse, count, variant)
    runs = runs + 1
    if reverse then
        side, enemy, source, dest = allies, central, thionville, verdun
    else
        side, enemy, source, dest = central, allies, verdun, thionville
    end
    away, field, rows = count or 2, variant or base, {}
    root = rt.hooks.start(rt, 18, nil, false, function(name)
        return name
    end)
    check(nil)
end
-- Only this Core instance records requests. Check order and audience on every call.
rt.core.operations.orders_row = function(_, _, _, q)
    confirm(q.kind == 'orders_row' and q.round == 18 and q.expires == 19 and q.side == side)
    confirm(q.id == 'V2_orders_51_' .. q.cause and (q.target == 'A' or q.target == 'B'))
    if #rows == 0 then
        confirm(q.cause == 'hold')
        check('holding', q.target)
    else
        confirm(#rows == 1 and q.target == rows[1].target)
        confirm(q.cause == 'broken' or q.cause == 'held' or q.cause == 'void')
        check('closed')
    end
    rows[#rows + 1] = q
end
local function send(e, expect, target)
    local before = #rows
    events = events + 1
    rt.core.dispatch(rt, root, e)
    confirm(not root.slots.orders.disabled and not next(root.active))
    assert(#rows == before + (expect and 1 or 0), e.kind .. ': unexpected row count')
    if expect then
        confirm(rows[#rows].cause == expect and rows[#rows].target == target)
    end
end
local function fact(kind, p, result)
    return {
        kind = kind,
        round = 18,
        id = 51,
        source = source,
        dest = dest,
        side = side,
        payload = p,
        result = result,
    }
end
local function start()
    return fact('orders_start', {
        role = 'defender',
        manual = true,
        campaign = true,
        verified = true,
        source_owner = enemy,
        dest_owner = side,
        age = 2,
        battles = 1,
        field = field,
        home = 2,
        away = away,
        clock = 'running',
        continuous = true,
    })
end
local function watch(point, a, b, clock)
    local p = { A = a or 'ours', B = b or 'ours', clock = clock or 'running', continuous = true }
    if point then
        p.challenge, p.visible, p.choice = point, true, true
    end
    return fact('orders_watch', p)
end
local function finish(a, b)
    return fact(
        'orders_end',
        { clock = 'expired', continuous = true, natural = true, A = a or 'ours', B = b or 'ours' },
        'timeout'
    )
end
local function gap()
    send({ kind = 'orders_gap', round = root.round })
    check('closed')
end
local function arm()
    send(start())
    check('armed')
end
local function lock(target)
    arm()
    send(watch(target), 'hold', target)
    check('holding', target)
end
local function retired()
    check('closed')
    send(start())
    send(watch('B'))
    send(finish())
    check('closed')
end

fresh()
send(start())
retired()
cfg.enabled = true
local function refuse(e)
    send(e)
    retired()
    confirm(#rows == 0)
    refused = refused + 1
end
local function unsupported_starts()
    -- No backfill on an unsupported start, even with a subsequent plausible challenge.
    for _, case in ipairs({
        { 'id', 0 },
        { 'id', 1.5 },
        { 'id', 1000000 },
        { 'id', '51' },
        { 'source' },
        { 'source', metz },
        { 'dest', metz },
        { 'dest', verdun },
        { 'side', allies },
        { 'side' },
        { 'payload' },
    }) do
        fresh()
        local e = start()
        e[case[1]] = case[2]
        refuse(e)
    end
    for _, case in ipairs({
        { 'verified' },
        { 'verified', false },
        { 'verified', 1 },
        { 'manual', false },
        { 'campaign', false },
        { 'role', 'attacker' },
        { 'role' },
        { 'field' },
        { 'field', base .. '_V1' },
        { 'field', 'FAR_20x25_MAP_02_000_GERMAN' },
        { 'age' },
        { 'age', 0 },
        { 'age', 1.5 },
        { 'age', 10001 },
        { 'battles' },
        { 'battles', 0 },
        { 'battles', '1' },
        { 'battles', 10001 },
        { 'source_owner' },
        { 'source_owner', central },
        { 'dest_owner', allies },
        { 'dest_owner' },
        { 'home', 1 },
        { 'home', 3 },
        { 'away', 0 },
        { 'away', 3 },
        { 'clock' },
        { 'clock', 'expired' },
        { 'continuous', false },
    }) do
        fresh()
        local e = start()
        e.payload[case[1]] = case[2]
        refuse(e)
    end
    fresh()
    refuse(watch('A'))
    fresh()
    arm()
    send(watch())
    refuse(finish()) -- no observed challenge
    for _, case in ipairs({
        { 'A', 'neutral' },
        { 'B', 'theirs' },
        { 'A' },
        { 'B', 'unknown' },
        { 'challenge', 'HQ' },
        { 'challenge', 'AB' },
        { 'choice', false },
        { 'choice' },
        { 'visible', false },
        { 'visible' },
        { 'clock' },
        { 'continuous' },
    }) do
        fresh()
        arm()
        local e = watch('A')
        e.payload[case[1]] = case[2]
        refuse(e)
    end
end
unsupported_starts()

local function directions()
    -- Same stream across directions, split, date variants and target letters.
    for _, reverse in ipairs({ false, true }) do
        for _, count in ipairs({ 1, 2 }) do
            for _, variant in ipairs({ base, base .. '_1916', base .. '_1918' }) do
                for _, point in ipairs({ 'A', 'B' }) do
                    local other = point == 'A' and 'B' or 'A'
                    fresh(reverse, count, variant)
                    arm()
                    send(start())
                    send(watch())
                    check('armed')
                    local first = watch(point, nil, nil, 'paused')
                    send(first, 'hold', point)
                    send(first)
                    send(start())
                    send(watch(other))
                    local declined = watch(nil, nil, nil, 'paused') -- declined offer: still live
                    declined.payload[other] = 'theirs'
                    send(declined)
                    send(declined)
                    send(watch())
                    check('holding', point)
                    send(finish(), 'held', point)
                    retired()
                    for _, owner in ipairs({ 'neutral', 'theirs' }) do
                        fresh(reverse, count, variant)
                        lock(point)
                        local flip = watch(other, nil, nil, 'paused')
                        flip.payload[point] = owner
                        send(flip, 'broken', point)
                        send(flip)
                        send(watch(point))
                        retired()
                    end
                end
            end
        end
    end
end
directions()
local function interruptions()
    -- Never let end-of-battle awards rescue a duty or turn an unknown into a loss.
    for _, result in ipairs({ 'surrender', 'ceasefire', 'retreat', 'all_points', 'forced', 'unknown', false }) do
        fresh()
        lock('A')
        local e = fact('orders_end', {}, result or nil)
        send(e, 'void', 'A')
        send(e)
        send(watch(nil, 'theirs', 'theirs'))
        send(watch())
        retired()
    end
    -- Discontinuity takes precedence even when settlement is otherwise known.
    for _, result in ipairs({ 'surrender', 'unknown', 'timeout' }) do
        fresh()
        lock('A')
        local e = finish()
        e.result = result
        e.payload.continuous = false
        send(e)
        retired()
    end
    for _, clock in ipairs({ 'running', 'paused' }) do
        fresh()
        lock('A')
        local e = finish()
        e.payload.clock = clock
        e.payload.natural = false
        send(e, 'void', 'A')
        send(e)
        retired()
        fresh()
        lock('A')
        e.payload.continuous = false
        send(e)
        retired()
        fresh()
        lock('A')
        e.payload.continuous = true
        e.payload.natural = true
        send(e)
        retired()
    end
    fresh()
    lock('B')
    send(finish(nil, 'neutral'), 'void', 'B')
    retired()
end
interruptions()
local function missing_inputs()
    for _, make in ipairs({ watch, finish }) do
        for _, key in ipairs({ 'source', 'dest', 'side', 'id', 'payload' }) do
            fresh()
            lock('A')
            local e = make()
            e[key] = nil
            send(e)
            retired()
        end
        for _, key in ipairs({ 'clock', 'continuous', 'A', 'B' }) do
            fresh()
            lock('B')
            local e = make()
            e.payload[key] = nil
            send(e)
            retired()
        end
    end
    fresh()
    lock('A')
    send(watch('HQ'))
    retired()
    fresh()
    lock('A')
    local other = finish()
    other.side, other.source, other.dest = allies, thionville, verdun
    send(other)
    retired()
    fresh()
    lock('A')
    local unproven = finish()
    unproven.payload.natural = nil
    send(unproven, 'void', 'A')
    retired()
    fresh()
    lock('B')
    local dispute = watch()
    dispute.payload.continuous = false
    send(dispute)
    retired()
    fresh()
    lock('A')
    local stale = finish()
    stale.id = 52
    send(stale)
    retired()
    fresh()
    lock('A')
    send({ kind = 'round', round = 19 })
    check('closed')
    local after = finish()
    after.round = 19
    send(after)
    check('closed')
    fresh()
    lock('A')
    gap()
    retired()
end
missing_inputs()
local function prior_battles()
    -- Same live prefix; only the final boundary or previous count differs.
    for _, prior in ipairs({ 0, 1 }) do
        for _, result in ipairs({ 'timeout', 'surrender', 'unknown' }) do
            fresh(false, 1)
            local e = start()
            e.payload.battles = prior
            send(e)
            send(watch('A'), prior == 1 and 'hold' or nil, 'A')
            send(watch(nil, nil, 'theirs', 'paused'))
            send(watch())
            local ending = result == 'timeout' and finish() or fact('orders_end', {}, result)
            send(ending, prior == 1 and (result == 'timeout' and 'held' or 'void') or nil, 'A')
            send(ending)
            retired()
        end
    end
    -- A direct off-round report is filtered by Core. The boundary MUST notice first.
    fresh()
    lock('A')
    local late = watch(nil, 'neutral')
    late.round = 17
    confirm(late.round ~= root.round)
    gap()
    send(late)
    retired()
end
prior_battles()
-- Restore tests exercise Store, not a claim of signal continuity after load.
local function corrupt(key, value)
    local saved = rt.util.copy(root)
    saved.slots.orders.data[key] = value
    confirm(not pcall(rt.hooks.start, rt, saved.round, saved, true))
    rejected = rejected + 1
end
local function restore_phases()
    for _, phase in ipairs({ 'empty', 'armed', 'holding', 'closed' }) do
        fresh()
        if phase == 'armed' then
            arm()
            corrupt('target', 'A')
        elseif phase == 'holding' then
            lock('B')
            corrupt('id', 0)
            corrupt('id', 1000000)
            corrupt('id', nil)
            corrupt('target', 'HQ')
            corrupt('target', nil)
            corrupt('side', 'unknown')
        elseif phase == 'closed' then
            gap()
            corrupt('side', side)
        end
        corrupt('extra', 1)
        corrupt('phase', 'resumed')
        local saved = root
        -- Only inactive saves remain valid with the rule switched back off.
        cfg.enabled = false
        local ok, restored = pcall(rt.hooks.start, rt, saved.round, saved, true)
        confirm(ok == (phase == 'empty' or phase == 'closed'))
        if ok then
            confirm(restored.slots.orders.data.phase == state().phase)
        end
        cfg.enabled = true
        root = rt.hooks.start(rt, saved.round, saved, true)
        confirm(state() ~= saved.slots.orders.data)
        gap()
        retired()
        reloads = reloads + 1
    end
end
restore_phases()

local function compare_responses()
    -- Fixed counterfactual histories, NOT a combat model. Characters for A then B:
    -- O = ours, N = neutral, T = theirs. Either response is affordable, never both.
    -- Seed, first challenge, commit A history, commit B history, expected outcomes.
    local seeds = {
        { 301, 'A', { 'OT' }, { 'NO', 'OO' }, 'held', 'broken' },
        { 302, 'B', { 'ON', 'OO' }, { 'TO' }, 'broken', 'held' },
        { 303, 'A', { 'OT' }, { 'OO' }, 'held', 'held' },
        { 304, 'A', { 'OO' }, { 'TO' }, 'held', 'broken' },
    }
    local owner = { O = 'ours', N = 'neutral', T = 'theirs' }
    for _, seed in ipairs(seeds) do
        for action = 1, 2 do
            local target, history, want = seed[2], seed[action + 2], seed[action + 4]
            assert(type(history) == 'table', 'missing response history')
            local final
            local function play_history(prior)
                fresh(false, 1)
                local e = start()
                e.payload.battles = prior
                send(e)
                send(watch(target), prior == 1 and 'hold' or nil, target)
                local broken = false
                for _, pair in ipairs(history) do
                    local a, b = owner[pair:sub(1, 1)], owner[pair:sub(2, 2)]
                    local observation = watch(nil, a, b)
                    local loss = observation.payload[target] ~= 'ours'
                    send(observation, prior == 1 and loss and not broken and 'broken' or nil, target)
                    broken = broken or loss
                    final = finish(a, b)
                end
                send(final, prior == 1 and not broken and 'held' or nil, target)
                if prior == 0 then
                    confirm(#rows == 0)
                else
                    confirm(rows[2].cause == want)
                end
                retired()
                branches = branches + 1
            end
            for _, prior in ipairs({ 0, 1 }) do
                play_history(prior)
            end
            print(seed[1], target, action == 1 and 'A' or 'B', table.concat(history, '>'), rows[2].cause)
        end
    end
end
compare_responses()
confirm(defaults.enabled == false and not lib('Config').enabled and not lib('Core').operations.orders_row)
print(
    'orders: roots, dispatches, refusals, restores, invalid loads, seed branches',
    runs,
    events,
    refused,
    reloads,
    rejected,
    branches
)
