-- One Allied window. Pending identity is derived from immutable card data and
-- the round, not arbitrary strings in a save. No index, grant or start call.
---@class V2CrisisPayload
---@field year? integer
---@field month? integer
---@field supply? integer
---@field resources? integer
---@field national_will? integer
---@field start? integer

---@class V2CrisisTerms
---@field object_type string
---@field cause string
---@field supply_cost integer
---@field resources_cost integer
---@field supply_gain integer
---@field will_gain? integer

---@class V2CrisisState
---@field phase? string
---@field start? integer
---@field card? string

---@class V2CrisisEvent
---@field kind string
---@field round integer
---@field side? string
---@field payload? V2CrisisPayload
---@field id? string
---@field object_type? string
---@field result? string

---@class V2CrisisIntent
---@field kind 'event'
---@field id string
---@field side string
---@field object_type string
---@field cause string
---@field expires integer

---@class V2CrisisRule
---@field id string
---@field version integer
---@field events table<string,boolean>
local rule = { id = 'crises', version = 1, events = { round = true, event_result = true, completion = true } }

---@param state V2CrisisState # candidate card and phase, or an empty slot
---@param cfg V2CrisisData # Allied decision window, prices and reserves
---@param round integer # current campaign round
---@param util {integer: fun(n:number?,low:integer,high:integer):boolean} # bounded integer checks supplied by the host
---@return boolean valid # card identity and phase fit this round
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
    local function valid_phase()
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
    return valid_phase()
end

---@param state V2CrisisState # private copy of card and phase, or an empty slot
---@param event V2CrisisEvent # round snapshot, offer receipt or completion
---@param cfg V2CrisisData # Allied decision window, prices and reserves
---@return V2CrisisState next_state # next ballot or relief phase
---@return V2CrisisIntent[] intents # at most one candidate event, never a grant
function rule.step(state, event, cfg)
    local round, phase, facts = event.round, state.phase, event.payload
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
    local function observe(payload)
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
    local function offer(card, payload)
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
    local function advance()
        if state.start and round <= state.start then
            return state, {}
        end
        if event.side ~= cfg.side or type(facts) ~= 'table' then
            return close()
        end
        -- Observe September first: no late entry, skipped month or replay.
        if not phase then
            return observe(facts)
        end
        if round ~= state.start + 1 or facts.year ~= cfg.year then
            return close()
        end
        local card
        if phase == 'watch' and facts.month == cfg.month then
            card = 'ballot'
        elseif phase == 'armed' and facts.month == cfg.month + 1 then
            card = 'relief'
        else
            return close()
        end
        return offer(card, facts)
    end
    if event.kind == 'round' then
        return advance()
    end

    local function receive()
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
            and type(facts) == 'table'
            and facts.start == round
        then
            if event.result == 'success' and state.card == 'ballot' then
                return { phase = 'armed', start = round }, {}
            end
            return close()
        end
        return state, {}
    end
    return receive()
end

return rule
