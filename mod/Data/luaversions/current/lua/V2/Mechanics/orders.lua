-- One battle per root. No field script, signal binding or HUD operation here.
local rule = {
    id = 'orders',
    version = 1,
    events = { orders_start = true, orders_watch = true, orders_end = true, orders_gap = true, round = true },
}

function rule.valid(state, cfg, _, util)
    if type(state) ~= 'table' then
        return false
    end
    if not next(state) then
        return true
    end
    for k in pairs(state) do
        if k ~= 'phase' and k ~= 'side' and k ~= 'id' and k ~= 'target' then
            return false
        end
    end
    if state.phase == 'closed' then
        return state.side == nil and state.id == nil and state.target == nil
    end
    if cfg.enabled ~= true or not cfg.defenders[state.side] or not util.integer(state.id, 1, 999999) then
        return false
    end
    if state.phase == 'armed' then
        return state.target == nil
    end
    return state.phase == 'holding' and (state.target == 'A' or state.target == 'B')
end

function rule.step(state, e, cfg)
    local phase, kind, p = state.phase, e.kind, e.payload
    local function close()
        return { phase = 'closed' }, {}
    end
    if phase == 'closed' or cfg.enabled ~= true or kind == 'orders_gap' or kind == 'round' then
        return close()
    end
    local edge = cfg.defenders[e.side]
    if
        not edge
        or edge.source ~= e.source
        or edge.dest ~= e.dest
        or type(p) ~= 'table'
        or (phase and (state.id ~= e.id or state.side ~= e.side))
    then
        return close()
    end

    local function positive(n, limit)
        return type(n) == 'number' and n >= 1 and n <= limit and n == math.floor(n)
    end
    local live_clock = p.clock == 'running' or p.clock == 'paused'
    local live = p.continuous == true and live_clock and e.result == nil
    if kind == 'orders_start' then
        if
            not live
            or not positive(e.id, 999999)
            or p.verified ~= true
            or p.manual ~= true
            or p.campaign ~= true
            or p.role ~= 'defender'
            or p.source_owner ~= edge.enemy
            or p.dest_owner ~= e.side
            or not cfg.fields[p.field]
            or not positive(p.age, 10000)
            or not positive(p.battles, 10000)
            or p.home ~= 2
            or (p.away ~= 1 and p.away ~= 2)
        then
            return close()
        end
        -- An echoed start must not drop an already locked target.
        if phase then
            return state, {}
        end
        return { phase = 'armed', side = e.side, id = e.id }, {}
    end
    if not phase then
        return close()
    end

    local function row(cause)
        local next_state = cause == 'hold' and state or { phase = 'closed' }
        return next_state,
            {
                {
                    kind = 'orders_row',
                    id = cfg.prefix .. state.id .. '_' .. cause,
                    cause = cause,
                    round = e.round,
                    expires = e.round + 1,
                    side = state.side,
                    target = state.target,
                },
            }
    end
    local function known(owner)
        return owner == 'ours' or owner == 'neutral' or owner == 'theirs'
    end
    if kind == 'orders_end' then
        if phase ~= 'holding' or p.continuous == false then
            return close()
        end
        -- Early settlement can itself change ownership. Never score those transfers.
        if e.result ~= 'timeout' then
            return row('void')
        end
        if p.continuous ~= true or not known(p.A) or not known(p.B) then
            return close()
        end
        if p.natural == false and live_clock then
            return row('void')
        end
        if p.clock ~= 'expired' then
            return close()
        end
        if p.natural ~= true or p[state.target] ~= 'ours' then
            return row('void')
        end
        return row('held')
    end
    if kind ~= 'orders_watch' or not live or not known(p.A) or not known(p.B) then
        return close()
    end
    if p.challenge ~= nil and p.challenge ~= 'A' and p.challenge ~= 'B' then
        return close()
    end
    if phase == 'holding' then
        if p[state.target] ~= 'ours' then
            return row('broken')
        end
        return state, {}
    end
    if p.A ~= 'ours' or p.B ~= 'ours' then
        return close()
    end
    if p.challenge == nil then
        return state, {}
    end
    if p.visible ~= true or p.choice ~= true then
        return close()
    end
    state.phase, state.target = 'holding', p.challenge
    return row('hold')
end

return rule
