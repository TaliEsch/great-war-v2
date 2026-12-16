-- Offline replay only. All identities, choices and transaction receipts below
-- are synthetic. No private campaign or installed files are needed.
local _, confirm, fixture = dofile('tools/lua/harness.lua')
local rule, cfg, rt = fixture.mechanic('preparation')
rt.modules = { { rule = rule, data = cfg } }
confirm(
    not rt.config.enabled
        and not rt.config.effects
        and not rt.core.operations.prep_choice
        and not rt.core.operations.prep_discount
)
confirm(not debug.getupvalue(rule.step, 1) and not debug.getupvalue(rule.valid, 1))
rt.config.enabled = true
local allied, central = 'Faction1_Strategic', 'Faction2_Strategic'
local verdun, thionville, metz = 'STRATEGIC_REGION_19', 'STRATEGIC_REGION_32', 'STRATEGIC_REGION_20'
local root, id, side, enemy, source, dest, out, choice, discount
local runs, copies, rejects = 0, 0, 0
local function state()
    return root.slots.preparation.data
end
local function phase(name)
    confirm(state().phase == name and not root.slots.preparation.disabled)
end
local function reload()
    local old = root
    root = rt.hooks.start(rt, root.round, root, true)
    confirm(state() ~= old.slots.preparation.data)
    copies = copies + 1
end
local function corrupt(key, value)
    local bad = rt.util.copy(root)
    bad.slots.preparation.data[key] = value
    confirm(not pcall(rt.hooks.start, rt, bad.round, bad, true))
    rejects = rejects + 1
end
local function new(reverse, start)
    if reverse then
        id, side, enemy, source, dest = 'V2_preparation_32_19_r19', central, allied, thionville, verdun
    else
        id, side, enemy, source, dest = 'V2_preparation_19_32_r19', allied, central, verdun, thionville
    end
    runs = runs + 1
    choice, discount = nil, nil
    root = rt.hooks.start(rt, start or 18, nil, false, function(name)
        return name
    end)
    if not start then
        rt.hooks.receive(rt, root, 19, { Round = 19 }, { kind = 'round' })
    end
    phase(nil)
end
-- Recorder exists only on this fixture's local Core. No price application.
local function record_discount(q, e)
    confirm(choice and not discount and q.kind == 'prep_discount' and q.cause == 'paid_supply')
    confirm(q.id == id .. '_' .. e.payload.battle and q.plan == id and q.battle == e.payload.battle)
    confirm(q.round == 21 and q.mode == e.payload.mode and q.fee == 100 and q.reduction == 75)
    phase('pending')
    discount = q
end
local function record(_, _, _, q, _, e)
    confirm(not out and q.side == side and q.source == source and q.dest == dest and q.role == 'attacker')
    confirm(q.round == e.round and q.expires == e.round + 1 and q.currency == 'Supply')
    if q.kind == 'prep_choice' then
        confirm(not choice and q.id == id and q.amount == -50 and q.cause == 'reserve_supply' and q.round == 19)
        confirm(q.supply == e.payload.supply)
        phase('offered')
        choice = q
    else
        record_discount(q, e)
    end
    out = q
end
rt.core.operations.prep_choice, rt.core.operations.prep_discount = record, record
local function send(e)
    out = nil
    rt.core.dispatch(rt, root, e)
    confirm(not root.slots.preparation.disabled and not next(root.active))
    return out
end
local function fact(kind, round, mode)
    local p = { source_owner = side, dest_owner = enemy, role = 'attacker', continuous = true }
    local e = {
        kind = kind,
        round = round or root.round,
        id = id,
        side = side,
        source = source,
        dest = dest,
        payload = p,
    }
    if kind == 'prep_offer' then
        p.cleared, p.supply = true, 550
    elseif kind == 'prep_payment' then
        e.result, p.currency, p.amount = 'paid', 'Supply', -50
        p.before, p.after = choice.supply, choice.supply - 50
    elseif kind == 'prep_attack' or kind == 'prep_settlement' then
        p.battle, p.mode, p.fee = 37, mode or 'manual', 100
        if kind == 'prep_attack' then
            p.first = true
        else
            e.result, p.request, p.currency, p.charged = 'applied', id .. '_37', 'Supply', 25
        end
    end
    return e
end
local function advance(n)
    confirm(not send(fact('round', n)))
end
local function offer()
    assert(send(fact('prep_offer')))
end
local function paid()
    offer()
    confirm(not send(fact('prep_payment')))
    phase('paid')
end
local function ready()
    paid()
    advance(20)
    phase('waiting')
    advance(21)
    phase('ready')
end
local function finish()
    advance(22)
    phase('closed')
    confirm(not send(fact('prep_offer')) and not send(fact('prep_attack')))
    advance(23)
    phase('closed')
end
local function churn(region)
    rt.hooks.receive(rt, root, root.round, { RegionID = region }, { kind = 'ownership' })
end

local function late_starts()
    -- Store.start must accept its empty seed and restore it even after the offer
    -- window, without granting a late offer, a catch-up or a ready attack.
    for _, start in ipairs({ 20, 21, 22, rt.config.max_round }) do
        new(false, start)
        confirm(not next(state()) and not send(fact('prep_offer')) and not send(fact('prep_attack')))
        reload()
        phase(nil)
        confirm(not next(state()) and not send(fact('prep_offer', 19)))
        confirm(not send(fact('prep_offer')) and not send(fact('prep_attack')))
        if start < rt.config.max_round then
            advance(start + 1)
            phase('closed')
            confirm(not send(fact('prep_attack')))
        end
        confirm(not choice and not discount)
    end
end
late_starts()
local function both_directions()
    -- Explicitly reverse the front in the second setup. Role, not a human flag,
    -- drives the same rule. Auto here assumes exactly the same absent fee hook.
    for _, reverse in ipairs({ false, true }) do
        for _, mode in ipairs({ 'manual', 'auto' }) do
            new(reverse)
            offer()
            reload()
            confirm(not send(fact('prep_offer')))
            confirm(not send(fact('completion')))
            phase('offered')
            confirm(not send(fact('prep_payment')))
            reload()
            phase('paid')
            confirm(not send(fact('prep_payment')))
            advance(20)
            reload()
            phase('waiting')
            advance(20)
            advance(21)
            advance(21)
            reload()
            phase('ready')
            churn(20)
            phase('ready')
            local other = fact('prep_attack')
            other.source, other.dest = verdun, metz
            confirm(not send(other))
            phase('ready')
            local attack = fact('prep_attack', 21, mode)
            local before = rt.util.copy(state())
            local after = rule.step(before, attack, cfg)
            confirm(before.phase == 'ready' and not before.battle and after.phase == 'pending')
            assert(send(attack))
            reload()
            phase('pending')
            confirm(not send(fact('prep_cancel')))
            phase('pending')
            confirm(not send(attack))
            attack.payload.battle = 38
            confirm(not send(attack))
            phase('pending')
            local receipt = fact('prep_settlement', 21, mode)
            confirm(not send(receipt))
            phase('used')
            reload()
            confirm(not send(fact('prep_cancel')))
            phase('used')
            confirm(not send(receipt) and not send(attack))
            phase('used')
            finish()
            reload()
            phase('closed')
        end
    end
end
both_directions()
-- Wrong or absent correlation, role, ownership or continuity at each boundary.
local function boundary(stage)
    new()
    if stage == 'prep_offer' then
        return fact(stage)
    end
    if stage == 'prep_payment' then
        offer()
        return fact(stage)
    end
    if stage == 'wait' then
        paid()
        return fact('round', 20)
    end
    if stage == 'ready' then
        paid()
        advance(20)
        return fact('round', 21)
    end
    ready()
    if stage == 'prep_settlement' then
        assert(send(fact('prep_attack')))
    end
    return fact(stage)
end
local function invalid(stage, key, value, nested)
    local e = boundary(stage)
    local t = nested and e.payload or e
    t[key] = value
    confirm(not send(e))
    if stage == 'prep_offer' then
        confirm(not choice)
    else
        phase('closed')
    end
    if stage == 'prep_payment' then
        confirm(not send(fact('prep_payment'))) -- valid same-round correction must not arm
        phase('closed')
        advance(20)
        advance(21)
        confirm(not send(fact('prep_attack')) and not discount)
    elseif stage == 'prep_attack' then
        local later = fact('prep_attack')
        later.payload.battle = 38
        confirm(not send(later) and not discount)
        phase('closed')
    elseif stage == 'prep_settlement' then
        confirm(not send(fact('prep_settlement')))
        phase('closed')
    elseif stage == 'wait' or stage == 'ready' then
        if stage == 'wait' then
            advance(21)
        end
        confirm(not send(fact('prep_attack')) and not discount)
    end
    finish()
end
local function invalid_boundaries()
    for _, stage in ipairs({ 'prep_offer', 'prep_payment', 'wait', 'ready', 'prep_attack', 'prep_settlement' }) do
        for _, field in ipairs({ 'id', 'source', 'dest', 'side', 'payload' }) do
            invalid(stage, field, nil)
        end
        for _, field in ipairs({ 'role', 'source_owner', 'dest_owner', 'continuous' }) do
            invalid(stage, field, nil, true)
        end
        invalid(stage, 'id', 'unknown')
        invalid(stage, 'side', central)
        invalid(stage, 'role', 'defender', true)
        invalid(stage, 'source_owner', central, true)
        invalid(stage, 'dest_owner', allied, true)
        invalid(stage, 'continuous', false, true)
        if stage ~= 'prep_attack' then
            invalid(stage, 'dest', metz)
            invalid(stage, 'source', metz)
        end
    end
    -- A nonempty string is not proof that the first order was unrelated.
    for _, bad in ipairs({ '?', 'strategic_region_32', 'STRATEGIC_REGION_032', verdun, 'STRATEGIC_REGION_33' }) do
        invalid('prep_attack', 'dest', bad)
    end
    for _, bad in ipairs({ '?', 'strategic_region_19', thionville }) do
        invalid('prep_attack', 'source', bad)
    end
    invalid('prep_payment', 'id', 'V2_preparation_32_19_r19')
end
invalid_boundaries()
local function invalid_payments()
    for _, n in ipairs({ 549, 550.5, -1, '550', false, 10000000 }) do
        invalid('prep_offer', 'supply', n, true)
    end
    invalid('prep_offer', 'supply', nil, true)
    invalid('prep_offer', 'cleared', nil, true)
    for _, result in ipairs({ 'declined', 'accepted', 'success', 'unknown', 'refused' }) do
        invalid('prep_payment', 'result', result)
        invalid('prep_settlement', 'result', result)
    end
    local stale = boundary('prep_payment')
    corrupt('supply', 549)
    corrupt('supply', nil)
    stale.payload.before, stale.payload.after = 600, 550
    confirm(not send(stale))
    phase('closed')
    finish()
    invalid('prep_payment', 'before', nil, true)
    invalid('prep_payment', 'after', 501, true)
    invalid('prep_payment', 'amount', 50, true)
    invalid('prep_payment', 'currency', 'Resources', true)
    for _, key in ipairs({ 'mode', 'first', 'battle', 'fee' }) do
        invalid('prep_attack', key, nil, true)
    end
    for _, n in ipairs({ 0, 1.5, 1000000, '37' }) do
        invalid('prep_attack', 'battle', n, true)
    end
    invalid('prep_attack', 'fee', 75, true)
    invalid('prep_attack', 'first', false, true)
    invalid('prep_attack', 'mode', 'unverified', true)
    for _, key in ipairs({ 'mode', 'battle', 'fee', 'charged', 'request', 'currency' }) do
        invalid('prep_settlement', key, nil, true)
    end
    invalid('prep_settlement', 'mode', 'auto', true)
    invalid('prep_settlement', 'battle', 38, true)
    invalid('prep_settlement', 'charged', 0, true)
    invalid('prep_settlement', 'request', id .. '_38', true)
end
invalid_payments()
local function interruptions()
    -- Churn before, during and after readiness; interruption never buys a retry.
    for _, stage in ipairs({ 'prep_offer', 'prep_payment', 'wait', 'ready', 'prep_attack', 'prep_settlement' }) do
        for _, region in ipairs({ 19, 32 }) do
            local e = boundary(stage)
            churn(region)
            churn(region)
            reload()
            phase('closed')
            confirm(not send(e))
            finish()
        end
    end
    for _, stage in ipairs({ 'prep_payment', 'wait', 'ready', 'prep_attack' }) do
        local e = boundary(stage)
        local before = state().phase
        for field, wrong in pairs({ id = 'unknown', side = enemy, source = metz, dest = metz }) do
            local cancel = fact('prep_cancel')
            cancel[field] = wrong
            confirm(not send(cancel))
            phase(before)
        end
        confirm(not send(fact('prep_cancel')))
        phase('closed')
        confirm(not send(e))
        finish()
    end
    for r = 19, 20 do
        new()
        paid()
        if r == 20 then
            advance(r)
        end
        confirm(not send(fact('prep_attack')))
        phase('closed')
        finish()
    end
end
interruptions()
local function attack_window()
    -- Wrong direction is not the scheduled attack; missing auto fee is not a later manual opportunity.
    new()
    ready()
    local reverse = fact('prep_attack')
    reverse.source, reverse.dest, reverse.side = dest, source, enemy
    confirm(not send(reverse))
    phase('ready')
    local auto = fact('prep_attack', 21, 'auto')
    auto.payload.fee = nil
    confirm(not send(auto))
    phase('closed')
    confirm(not send(fact('prep_attack')))
    finish()
    new()
    ready()
    assert(send(fact('prep_attack')))
    local unknown = fact('prep_settlement')
    unknown.result = 'unknown'
    confirm(not send(unknown) and not send(fact('prep_settlement')) and not send(fact('prep_attack')))
    phase('closed')
    finish()
    new()
    paid()
    advance(21)
    phase('closed')
    finish()
    new()
    offer()
    advance(20)
    confirm(not send(fact('prep_payment', 19)))
    finish()
    new()
    ready()
    confirm(not send(fact('prep_attack', 20)))
    phase('ready')
    finish()
    new()
    ready()
    assert(send(fact('prep_attack')))
    reload()
    finish()
    confirm(not send(fact('prep_settlement', 21)))
    phase('closed')
end
attack_window()
local function damaged_plans()
    new()
    ready()
    corrupt('plan', 'fake')
    corrupt('extra', true)
    corrupt('phase', 'paid')
    corrupt('phase', 'used')
    corrupt('phase', 'pending')
    corrupt('battle', 37)
    assert(send(fact('prep_attack')))
    corrupt('mode', 'other')
    corrupt('battle', -1)
    corrupt('plan', nil)
    finish()
    corrupt('plan', id)
    corrupt('phase', 'unknown')
end
damaged_plans()

-- Paired counterfactuals, not a currency adapter or a battle simulation.
local pairs_run, better, worse, blocked = 0, 0, 0, 0
local function compare_payments()
    for _, reverse in ipairs({ false, true }) do
        for _, balance in ipairs({ 549, 550, 600, 650, 2000 }) do
            for _, attacks in ipairs({ false, true }) do
                new(reverse)
                local e = fact('prep_offer')
                e.payload.supply = balance
                local q = send(e)
                confirm((q ~= nil) == (balance >= 550))
                local stock = balance - (attacks and 100 or 0)
                local alternate = stock
                if q then
                    confirm(not send(fact('prep_payment')))
                    alternate = alternate + q.amount
                else
                    blocked = blocked + 1
                end
                advance(20)
                advance(21)
                if attacks then
                    local request = send(fact('prep_attack'))
                    confirm((request ~= nil) == (q ~= nil))
                    if request then
                        confirm(not send(fact('prep_settlement')))
                        phase('used')
                        alternate = alternate + request.reduction
                    end
                end
                confirm(alternate - stock == (q and (attacks and 25 or -50) or 0))
                if alternate > stock then
                    better = better + 1
                elseif alternate < stock then
                    worse = worse + 1
                end
                pairs_run = pairs_run + 1
                finish()
            end
        end
    end
end
compare_payments()
-- An intervening 100-Supply bill at 600 leaves the stock warning reserve
-- intact only without prepayment, even if the intended battle is later fought.
new()
local terms = fact('prep_offer')
terms.payload.supply = 600
local charge = assert(send(terms)).amount
confirm(not send(fact('prep_payment')))
advance(20)
confirm(600 - 100 == cfg.floor and 600 + charge - 100 < cfg.floor)
finish()
print(
    (
        'preparation: %d starts, %d restore copies, %d invalid restores rejected; '
        .. '%d pairs: %d higher Supply, %d lower, %d ineligible (synthetic)'
    ):format(runs, copies, rejects, pairs_run, better, worse, blocked)
)
