-- One battle per root. No field script, signal binding or HUD operation here.
---@class V2Defender
---@field source string
---@field dest string
---@field enemy string

---@class V2OrdersFacts
---@field clock? string
---@field continuous? boolean
---@field verified? boolean
---@field manual? boolean
---@field campaign? boolean
---@field role? string
---@field source_owner? string
---@field dest_owner? string
---@field field? string
---@field age? integer
---@field battles? integer
---@field home? integer
---@field away? integer
---@field A? string
---@field B? string
---@field natural? boolean
---@field challenge? string
---@field visible? boolean
---@field choice? boolean

---@class V2OrdersState
---@field phase? string
---@field side? string
---@field id? integer
---@field target? string

---@class V2OrdersEvent
---@field kind string
---@field round integer
---@field side? string
---@field id? integer
---@field source? string
---@field dest? string
---@field result? string
---@field payload? V2OrdersFacts

---@class V2OrdersIntent
---@field kind 'orders_row'
---@field id string
---@field cause string
---@field round integer
---@field expires integer
---@field side string
---@field target string

---@class V2OrdersRule
---@field id string
---@field version integer
---@field events table<string,boolean>
local rule = {
    id = 'orders',
    version = 1,
    events = { orders_start = true, orders_watch = true, orders_end = true, orders_gap = true, round = true },
}

---@param state V2OrdersState # candidate defender, battle ID and watched point
---@param cfg V2OrdersData # defender routes and eligible fields
---@param _ integer # campaign round; battle identity is independent of it
---@param util {integer: fun(n:number?,low:integer,high:integer):boolean} # bounded integer checks supplied by the host
---@return boolean valid # phase matches a permitted defender and target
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
    local function valid_phase()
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
    return valid_phase()
end

---@param state V2OrdersState # private copy of defender, battle ID and watched point
---@param e V2OrdersEvent # battle observation, outcome or continuity break
---@param cfg V2OrdersData # defender routes and eligible fields
---@return V2OrdersState next_state # next watch phase for this battle
---@return V2OrdersIntent[] intents # zero or one proposed orders row, not a HUD write
function rule.step(state, e, cfg)
    local phase, kind, payload = state.phase, e.kind, e.payload
    local function close()
        return { phase = 'closed' }, {}
    end
    if phase == 'closed' or cfg.enabled ~= true or kind == 'orders_gap' or kind == 'round' then
        return close()
    end
    local edge = cfg.defenders[e.side]
    local function matched_payload()
        if
            not edge
            or edge.source ~= e.source
            or edge.dest ~= e.dest
            or type(payload) ~= 'table'
            or (phase and (state.id ~= e.id or state.side ~= e.side))
        then
            return nil
        end
        return payload
    end
    local p = matched_payload()
    if not p then
        return close()
    end

    local function positive(n, limit)
        return type(n) == 'number' and n >= 1 and n <= limit and n == math.floor(n)
    end
    local live_clock = p.clock == 'running' or p.clock == 'paused'
    local live = p.continuous == true and live_clock and e.result == nil
    local function valid_start()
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
            return false
        end
        return true
    end
    if kind == 'orders_start' then
        if not valid_start() then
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
    local function settle()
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
    if kind == 'orders_end' then
        return settle()
    end
    local function watch()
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
    return watch()
end

return rule
