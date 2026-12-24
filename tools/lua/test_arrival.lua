-- The existing campaign receipt binds two leaves. No star getter or assumed source.
return function(confirm, fixture, source, start, facts, push)
    local env, open, history = start(fixture, source)
    local _, _, _, lib = fixture.mechanic('carry', source)
    local frontier = lib('Frontier')
    for _, region in ipairs({ 19, 32 }) do
        local _, visit, here, there, rule = push(fixture, source, region)
        here.region, there.region = 8, 8
        local invalid, why = history.advance(env, open(), 1, here, visit.pair, there)
        confirm(not invalid and why:find('unsupported approach', 1, true))
        here.region, there.region = region, region
        local h = assert(open())
        local seen = assert(history.advance(env, h, 1, here, visit.pair, there))
        local before = seen.battle.before
        confirm(not before.origin and not before.source and before.instance == here.instance)
        confirm(seen.latest.holder == before.attacker and seen.battle.previous == 2 and seen.battle.age == 15)
        local saved = h.save()
        local cold = assert(open(saved))
        local nextvisit = cold.read(region, 2)
        local plan = assert(frontier.cross(rule, here, nextvisit, there, env.rt.util))
        confirm(#plan.sites.works == 3 and #plan.order == 2 and #plan.sites.inside == 1)
        there.age = 16
        confirm(not frontier.cross(rule, here, nextvisit, there, env.rt.util))
        local delayed = assert(open())
        confirm(history.advance(env, delayed, 1, here, visit.pair, there))
        local mixed = delayed.save()
        local quiet = facts(env, region, 'quiet', 2, 3)
        confirm(not delayed.record(2, 15, nil, quiet))
        local realigned = assert(open(mixed))
        confirm(realigned.record(2, 16, nil, quiet))
        mixed = realigned.save()
        confirm(open(mixed))
        local older = mixed.index.slots.history.data.entries[env.history.key(region, 2)].latest
        older.age = 15
        confirm(not open(mixed))
        for key, bad in pairs({
            age = 14,
            previous = 4,
            defender = 'unknown',
            instance = here.instance,
            region = 8,
            maximum = 5,
            ordinary = false,
        }) do
            local old = there[key]
            there[key] = bad
            confirm(not history.advance(env, open(), 1, here, visit.pair, there))
            there[key] = old
        end
        confirm(not history.advance(env, open(), 1, here, visit.pair, here))
        local key = env.history.key(region, 2)
        local receipt = saved.index.slots.history.data.entries[key].latest
        local function reject(t, k, v)
            local old = t[k]
            t[k] = v
            confirm(not open(saved))
            t[k] = old
        end
        reject(receipt.before, 'source', env.depthData.routes[region].source)
        reject(receipt.before, 'age', 14)
        reject(receipt.before, 'previous', 1)
        reject(receipt.settled, 'age', 14)
        reject(receipt.settled, 'previous', 2)
        reject(receipt.settled, 'instance', here.instance)
        reject(receipt.settled, 'dest', region == 32 and 19 or 32)
        reject(receipt.settled, 'stars', receipt.before.stars)
        reject(receipt, 'year', 1917)
        reject(receipt, 'result', 'auto')
        reject(receipt, 'result', 'quiet')
        confirm(open(saved))
    end
end
