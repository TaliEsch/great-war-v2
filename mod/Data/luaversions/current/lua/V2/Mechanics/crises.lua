-- One Allied window. Pending identity is derived from immutable card data and
-- the round, not arbitrary strings in a save. No index, grant or start call.
local rule = { id = 'crises', version = 1, events = { round = true, event_result = true, completion = true } }

function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' then
        return false
    end
    if next(state) == nil then
        return true
    end
    for key in pairs(state) do
        if key ~= 'phase' and key ~= 'start' and key ~= 'card' then
            return false
        end
    end
    if state.phase == 'closed' then
        return state.start == nil and state.card == nil
    end
    if state.start ~= round or not util.integer(state.start, 1, round) then
        return false
    end
    if state.phase == 'watch' or state.phase == 'armed' then
        return state.card == nil
    end
    return (state.phase == 'offered' or state.phase == 'started')
        and (state.card == 'ballot' or state.card == 'relief')
        and cfg[state.card] ~= nil
end

function rule.step(state, event, cfg)
    local round, phase, payload = event.round, state.phase, event.payload
    local function close()
        return { phase = 'closed' }, {}
    end
    local function id(card)
        return 'V2_crises_' .. card .. '_' .. round
    end
    local function integer(value, minimum, maximum)
        return type(value) == 'number' and value >= minimum and value <= maximum and value == math.floor(value)
    end
    if phase == 'closed' then
        return state, {}
    end
    if event.kind == 'round' then
        if state.start and round <= state.start then
            return state, {}
        end
        if event.side ~= cfg.side or type(payload) ~= 'table' then
            return close()
        end
        -- Observe September first: no late entry, skipped month or replay.
        if not phase then
            if
                not integer(payload.year, 1, cfg.year)
                or not integer(payload.month, 1, 12)
                or (payload.year == cfg.year and payload.month >= cfg.month)
            then
                return close()
            end
            if payload.year == cfg.year and payload.month == cfg.month - 1 then
                return { phase = 'watch', start = round }, {}
            end
            return state, {}
        end
        if round ~= state.start + 1 or payload.year ~= cfg.year then
            return close()
        end
        local card
        if phase == 'watch' and payload.month == cfg.month then
            card = 'ballot'
        elseif phase == 'armed' and payload.month == cfg.month + 1 then
            card = 'relief'
        else
            return close()
        end
        local terms = cfg[card]
        if
            not integer(
                payload.supply,
                cfg.supply_floor + terms.supply_cost,
                cfg.max_currency - terms.supply_gain
            )
            or not integer(payload.resources, cfg.resources_floor + terms.resources_cost, cfg.max_currency)
            or (card == 'relief' and not integer(payload.national_will, 1, cfg.max_will - terms.will_gain))
        then
            return close()
        end
        return { phase = 'offered', card = card, start = round }, {
            {
                kind = 'event',
                id = id(card),
                side = cfg.side,
                object_type = terms.object_type,
                cause = terms.cause,
                expires = round + 1,
            },
        }
    end

    if
        not state.card
        or round ~= state.start
        or event.side ~= cfg.side
        or event.id ~= id(state.card)
        or event.object_type ~= cfg[state.card].object_type
    then
        return state, {}
    end
    if event.kind == 'event_result' and phase == 'offered' then
        if event.result ~= 'accepted' then
            return close()
        end
        return { phase = 'started', card = state.card, start = state.start }, {}
    elseif
        event.kind == 'completion'
        and phase == 'started'
        and type(payload) == 'table'
        and payload.start == round
    then
        if event.result == 'success' and state.card == 'ballot' then
            return { phase = 'armed', start = round }, {}
        end
        return close()
    end
    return state, {}
end

return rule
