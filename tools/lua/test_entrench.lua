-- A role, not a faction benefit. Both approval and refusal spend the only claim.
return function(confirm, fixture, source)
    local rule, cfg, rt = fixture.mechanic('entrench', source)
    rt.config.enabled = true
    rt.modules = { { rule = rule, data = cfg } }
    for key in pairs(cfg) do
        local wrong = rt.util.copy(cfg)
        wrong[key] = nil
        confirm(not rule.valid({}, wrong, 0))
    end
    confirm(not rule.valid({}, cfg, 1))
    confirm(not rule.valid({ allowance = 23 }, cfg, 0))
    confirm(not rule.valid({ allowance = 24, more = 1 }, cfg, 0))
    local function check(attacker, defender, key, value)
        local root = rt.store.start(rt, 0)
        local function claim(field)
            local event = {
                kind = 'new_ground',
                round = 0,
                attacker = attacker,
                defender = defender,
                bare = true,
                displaced = true,
                funds = 1050,
            }
            if field then
                event[field] = value
            end
            rt.core.dispatch(rt, root, event)
            local slot = root.slots.entrench
            confirm(not slot.disabled and not next(root.active))
            return slot.data.allowance
        end
        confirm(claim(key) == (key and 0 or 24), key)
        confirm(claim() == 0)
        confirm(claim() == 0)
    end
    for _, pair in ipairs({ { 'Faction1', 'Faction2' }, { 'Faction2', 'Faction1' } }) do
        local a, b = pair[1], pair[2]
        check(a, b)
        check(a, b, 'bare', false)
        check(a, b, 'displaced', false)
        check(a, b, 'attacker', b)
        check(a, b, 'defender', 'Neutral')
        for _, funds in ipairs({ -1, 999976, 0.5, '1' }) do
            check(a, b, 'funds', funds)
        end
    end
end
