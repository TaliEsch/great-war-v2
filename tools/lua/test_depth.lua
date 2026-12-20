-- The fixture supplies the uninterrupted history. Neither campaign nor observer emits it yet.
return function(confirm, fixture, source, export)
    local rule, cfg, rt = fixture.mechanic('depth', source)
    confirm(not rt.config.enabled and not rt.config.effects)
    rt.modules = { { rule = rule, data = cfg } }
    rt.config.enabled = true
    local opening, deeper = 'FAR_20X25_MAP_02', 'V2_THIONVILLE_EXT_SLICE2'
    local header = 'schema=1\nregion,depth,faction,instance_name,marker\n'
    confirm(export(cfg) == header .. '32,2,ALLIED,' .. deeper .. '_ALLIED_1916,-1\n')
    for key, bad in pairs({
        source = cfg.dest,
        dest = 'STRATEGIC_REGION_032',
        attacker = cfg.defender,
        defender = cfg.attacker,
        ground = { opening, 'V2_ALT\n32,2,ALLIED,X' },
    }) do
        local invalid = rt.util.copy(cfg)
        invalid[key] = bad
        confirm(not pcall(export, invalid))
    end
    local function reading(stars)
        return {
            source = 'STRATEGIC_REGION_19',
            dest = 'STRATEGIC_REGION_32',
            attacker = 'Faction1_Strategic',
            defender = 'Faction2_Strategic',
            origin = 3,
            originMaximum = 4,
            stars = stars,
            maximum = 4,
        }
    end
    local function order(mode, stars)
        local history = { order = reading(stars), continuous = true }
        if mode == 'return' then
            history.grade = stars == 4 and 'TacticalMinorLoss' or 'TacticalGreatVictory'
            history.before, history.settled = reading(4), reading(stars)
        end
        return { kind = 'depth_order', round = 0, result = mode, payload = history }
    end
    local cases = 0
    local function check(event, expected)
        expected = expected or false
        local root = rt.store.start(rt, 0)
        rt.core.dispatch(rt, root, event)
        local slot = root.slots.depth
        confirm(not slot.disabled and slot.data.ground == expected and not next(root.active))
        local reloaded = rt.store.start(rt, 0, root, true)
        confirm(reloaded.slots.depth.data.ground == expected and reloaded.slots.depth.data ~= slot.data)
        cases = cases + 1
        return reloaded
    end
    check(order('opening', 4), opening)
    check(order('return', 4), opening) -- E11: unchanged target, even though the battle count increased.
    local push = check(order('return', 3), deeper) -- E27: only the target lost a star.
    rt.core.dispatch(rt, push, order('return', 4))
    confirm(push.slots.depth.data.ground == deeper)
    push.slots.depth.data.ground = 'FAR_20X25_MAP_02_000_ALLIED_1918'
    confirm(not pcall(rt.store.start, rt, 0, push, true))
    for _, n in ipairs({ 0, 1, 2, 3, 3.5, 5, '3', false }) do
        check(order('opening', n))
        if n ~= 3 then
            check(order('return', n))
        end
    end
    for _, frame in ipairs({ 'before', 'settled', 'order' }) do
        local missing = order('return', 3)
        missing.payload[frame] = nil
        check(missing)
        for key, wrong in pairs({
            source = 'STRATEGIC_REGION_85',
            dest = 'STRATEGIC_REGION_20',
            attacker = cfg.defender,
            defender = cfg.attacker,
            origin = 2,
            originMaximum = 5,
            maximum = 5,
            stars = frame == 'before' and 3 or 4,
        }) do
            local event = order('return', 3)
            event.payload[frame][key] = wrong
            check(event)
            event.payload[frame][key] = nil
            check(event)
        end
    end
    local gap = order('return', 3)
    gap.payload.continuous = false
    local closed = check(gap)
    rt.core.dispatch(rt, closed, order('return', 3))
    confirm(closed.slots.depth.data.ground == false)
    gap.payload.continuous = nil
    check(gap)
    local mixed = order('return', 4)
    mixed.result = 'opening'
    check(mixed)
    check(order('GreatVictory', 3))
    local evidence = order('return', 4)
    evidence.payload.grade = 'TacticalGreatVictory'
    check(evidence, opening) -- A result without lost ground is not a push.
    evidence = order('return', 3)
    for _, wrong in ipairs({ 'TacticalMinorLoss', 'TacticalMajorVictory', 'GreatVictory', true }) do
        evidence.payload.grade = wrong
        check(evidence)
    end
    evidence.payload.grade = nil
    check(evidence)
    local early = order('opening', 4)
    early.payload.grade = 'TacticalGreatVictory'
    check(early)
    confirm(cases == 80)
    local pending = rt.store.start(rt, 0)
    confirm(not next(pending.slots.depth.data))
    pending.slots.depth.data.extra = 'unexpected'
    confirm(not pcall(rt.store.start, rt, 0, pending, true))
    confirm(not pcall(rt.store.start, rt, 1))
    for key, value in pairs(cfg) do
        local invalid = rt.util.copy(cfg)
        invalid[key] = nil
        rt.modules[1].data = invalid
        confirm(not pcall(rt.store.start, rt, 0), key)
        confirm(cfg[key] == value)
    end
    rt.modules[1].data = cfg
    for _, invalid in ipairs({ false, { opening }, { '', deeper }, { opening, opening } }) do
        cfg.ground = invalid
        confirm(not pcall(rt.store.start, rt, 0))
    end
end
