-- Use the real dispatcher. Never accept a confirmation without its matching choice.
return function(confirm, fixture, source)
    local rule, cfg, rt = fixture.mechanic('parapet', source)
    rt.config.enabled = true
    rt.modules = { { rule = rule, data = cfg } }
    for key in pairs(cfg) do
        local broken = rt.util.copy(cfg)
        broken[key] = nil
        confirm(not rule.valid({}, broken, 0, rt.util))
    end
    for _, invalid in ipairs({
        { phase = false },
        { phase = 'ordered' },
        { funds = 30 },
        { phase = 'quoted', funds = 1, x = 2 },
        { phase = 'wrong', funds = 1 },
    }) do
        confirm(not rule.valid(invalid, cfg, 0, rt.util))
    end
    local function start()
        local root = rt.store.start(rt, 0)
        return function(kind, button, funds, wrong, stale)
            rt.core.dispatch(rt, root, {
                kind = kind,
                round = 0,
                button = button,
                object_type = wrong or 'V2_TURN_AT_X',
                unchanged = not stale,
                funds = funds or 1,
            })
            confirm(not next(root.active))
            local slot = root.slots.parapet
            return slot.disabled and 'disabled' or slot.data.phase
        end
    end
    local function sequence(pay)
        local send = start()
        local action = pay and 'V2_X_TURN' or 'V2_X_KEEP'
        confirm(send('offer') == 'quoted')
        confirm(send('answer', action) == (pay and 'turn' or 'keep'))
        confirm(send('answer', action .. '_CONFIRM') == (pay and 'ordered' or 'kept'))
        confirm(send('answer', action .. '_CONFIRM') == 'closed')
        confirm(send('offer') == 'closed')
    end
    sequence(true)
    sequence(false)
    for _, amount in ipairs({ 0, -1, 1.1, 1000000, '1' }) do
        confirm(start()('offer', nil, amount) ~= 'quoted')
    end
    for _, action in ipairs({ 'V2_X_TURN', 'V2_X_KEEP' }) do
        for _, fault in ipairs({ 'wrong', 'expired', 'stale', 'price', 'inverted', 'again', 'skip' }) do
            local ask = start()
            confirm(ask('offer') == 'quoted')
            if fault ~= 'skip' then
                ask('answer', action)
            end
            if fault == 'expired' then
                ask('cancel')
            end
            local final = action .. '_CONFIRM'
            if fault == 'inverted' then
                final = action == 'V2_X_TURN' and 'V2_X_KEEP_CONFIRM' or 'V2_X_TURN_CONFIRM'
            end
            if fault == 'again' then
                final = action
            end
            confirm(
                ask(
                    'answer',
                    final,
                    fault == 'price' and 2 or 1,
                    fault == 'wrong' and 'OTHER',
                    fault == 'stale'
                ) == 'closed',
                fault
            )
            confirm(ask('answer', action .. '_CONFIRM') == 'closed')
        end
    end
end
