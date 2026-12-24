-- The engine double only records exact requests. Exercise the real dispatch,
-- ordinary closing packet, two unrelated regions and a cold ticket change.
local function bridge(transport)
    local box = transport.mailbox()
    function box.api.clear()
        box.rules = {}
        return true
    end
    function box.api.rule(id, depth, side, leaf)
        local name = table.concat({ id, depth, side, leaf or 'override' }, ':')
        assert(not box.rules[name], 'duplicate rule')
        box.rules[name] = true
        return not box.fail
    end
    return box
end

local function returnTrip(confirm, env, transport, standing)
    local box = bridge(transport)
    local state, phase = standing.resume(env, box.api, nil, false)
    standing.arm(env, box.api, state)
    confirm(phase == 'fresh' and not next(box.rules))
    transport.deliver(env, box, 32, 17, 2, 192, 1)
    state, phase = standing.resume(env, box.api, state, true)
    confirm(phase == 'return' and state.book.fields['32:1'].count == 192)
    standing.arm(env, box.api, state)
    box.values['df.in'] = nil
    box.returned = true
    state, phase = standing.resume(env, box.api, state, true)
    confirm(phase:match('no closing record') and state.book.fields['32:1'].count == 192)
    local cold = bridge(transport)
    local loaded, why = standing.resume(env, cold.api, state, true)
    standing.arm(env, cold.api, loaded)
    confirm(why == 'load' and state.ticket ~= loaded.ticket and cold.values['df.g.32.1'])
    confirm(not cold.rules['32:1:ALLIED:override'])
end

return function(confirm, env, transport, lib, north, south)
    local standing = lib('V2_Front_Standing')
    env.rt.config.enabled = true
    env.settlement = lib('Settlement')
    env.ground = lib('V2_Front_GroundBook')
    returnTrip(confirm, env, transport, standing)
    local box = bridge(transport)
    local session = env.ground.open(env)
    session.record(north.here, north.first)
    session.record(south.here, south.first)
    local state = { version = 3, ticket = 'DF_31_2', book = session.save() }
    standing.arm(env, box.api, state)
    confirm(box.rules['32:2:ALLIED:override'] and box.rules['19:3:GERMAN:override'])
    local forward = standing.plan(env, box.api, state.ticket, north.there)
    confirm(forward.count == 2 and not forward.returning)
    session.record(north.there, north.second)
    session.record(south.there, south.second)
    state.book = session.save()
    box = bridge(transport)
    local cold = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, cold)
    local leaf = '32:1:ALLIED:FAR_20X25_MAP_02_000_ALLIED_'
    confirm(box.rules[leaf .. '1916'] and box.rules[leaf .. '1918'])
    confirm(box.rules['19:2:GERMAN:override'] and not box.rules['19:3:GERMAN:override'])
    confirm(not box.rules['32:2:ALLIED:override'])
    confirm(standing.plan(env, box.api, cold.ticket, north.target).returning)
    confirm(standing.plan(env, box.api, cold.ticket, south.target).returning)
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, north.there))
    confirm(not pcall(standing.plan, env, box.api, state.ticket, north.target))
    box.values['df.g.32.1'] = box.values['df.g.19.2']
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, north.target))
    confirm(standing.plan(env, box.api, cold.ticket, south.target).returning)
    box = bridge(transport)
    box.fail = true
    confirm(not pcall(standing.arm, env, box.api, cold) and not next(box.rules))
    confirm(cold.book.fields['19:2'] and cold.book.fields['32:1'])
end
