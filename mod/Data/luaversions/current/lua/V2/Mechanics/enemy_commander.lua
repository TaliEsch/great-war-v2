-- Pure deterministic Stage 1 Enemy Commander V2 rule (`{id, version, events, valid, step}`):
-- 4 locked personas, reserve-scaled yield-ground defence, defensive artillery killbox,
-- and zero defensive bombers.
---@class V2EnemyCommanderState: V2RuleState
---@field persona_id? string
---@field yielded? boolean
---@field yielded_trench_id? integer
---@field yielded_x? number
---@field yielded_y? number
---@field arty_prep_done? boolean
---@field live_ticks? integer
---@field yield_tick? integer
---@field last_reserves? integer
---@field last_field_count? integer
---@field last_field_hp? number
---@field losses_per_min? number
---@field last_pressure? number
---@field last_willingness? number
---@field last_action? string
---@field fire_arty? boolean
---@field stop_feeding? boolean
---@field allow_bomber? boolean

---@class V2DefenseSnapshot
---@field losses_per_min number
---@field tank_threat boolean
---@field forward_contested boolean
---@field has_prepared_rear boolean
---@field reserves integer
---@field supply number
---@field yielded boolean
---@field arty_ready boolean
---@field arty_prep_done boolean
---@field elapsed_since_yield number
---@field other_sector_bleeding? boolean

---@class V2DefenseDecision
---@field action 'HOLD'|'HOLD_NO_REAR'|'STOP_FEEDING'|'YIELD_TO_NEXT_LINE'|'HOLD_REAR_KILLBOX'|'COUNTERATTACK'
---@field stop_feeding boolean
---@field fire_arty boolean
---@field allow_bomber boolean
---@field willingness number
---@field pressure number
---@field reason string

---@class V2EnemyCommanderEvent: V2Event
---@field payload? table

local M = {
    id = 'enemy_commander',
    version = 1,
    events = { ai_select = true, ai_defense = true, ai_arty_fired = true },
}

local STATE_KEYS = {
    persona_id = 'string',
    yielded = 'boolean',
    yielded_trench_id = 'number',
    yielded_x = 'number',
    yielded_y = 'number',
    arty_prep_done = 'boolean',
    live_ticks = 'number',
    yield_tick = 'number',
    last_reserves = 'number',
    last_field_count = 'number',
    last_field_hp = 'number',
    losses_per_min = 'number',
    last_pressure = 'number',
    last_willingness = 'number',
    last_action = 'string',
    fire_arty = 'boolean',
    stop_feeding = 'boolean',
    allow_bomber = 'boolean',
}

local function clamp(value, lo, hi)
    if value < lo then
        return lo
    end
    if value > hi then
        return hi
    end
    return value
end

---Verify the 4 locked personas have strictly increasing yield willingness and zero defensive bombers.
---@param data V2EnemyCommanderData
---@return boolean
function M.valid_personas(data)
    if type(data) ~= 'table' or type(data.order) ~= 'table' or #data.order ~= 4 then
        return false
    end
    local prev = -1
    for i = 1, #data.order do
        local id = data.order[i]
        local spec = data.personas and data.personas[id]
        if type(spec) ~= 'table' or spec.id ~= id or spec.allow_def_bomber ~= false then
            return false
        end
        if type(spec.yield_willingness) ~= 'number' or spec.yield_willingness <= prev then
            return false
        end
        if type(spec.min_comm_trenches) ~= 'number' or spec.min_comm_trenches < data.min_comm_floor then
            return false
        end
        prev = spec.yield_willingness
    end
    return true
end

---Look up a persona by ID, returning nil when unknown.
---@param data V2EnemyCommanderData
---@param id string?
---@return V2PersonaSpec?
function M.get_persona(data, id)
    if type(data) ~= 'table' or type(data.personas) ~= 'table' or type(id) ~= 'string' then
        return nil
    end
    return data.personas[id]
end

---Deterministically select one of the 4 personas from an integer seed, avoiding immediate repeat.
---@param data V2EnemyCommanderData
---@param seed integer
---@param prev_id string?
---@return V2PersonaSpec
function M.select_persona(data, seed, prev_id)
    local count = #data.order
    local n = math.floor(math.abs(seed or 0))
    local idx = (n % count) + 1
    local chosen = data.order[idx]
    if prev_id ~= nil and chosen == prev_id and count > 1 then
        idx = (idx % count) + 1
        chosen = data.order[idx]
    end
    return data.personas[chosen]
end

---Minimum pre-battle communication trench target for a persona (always >= 4).
---@param data V2EnemyCommanderData
---@param persona V2PersonaSpec
---@return integer
function M.comm_trench_target(data, persona)
    return math.max(data.min_comm_floor, persona.min_comm_trenches)
end

---Scale a persona's locked yield willingness using live infantry reserves.
---@param data V2EnemyCommanderData
---@param persona V2PersonaSpec
---@param reserves integer
---@return number
function M.effective_willingness(data, persona, reserves)
    local w = persona.yield_willingness
    if reserves <= data.reserve_low then
        w = w + 0.25
    elseif reserves >= data.reserve_high then
        w = w - 0.20
    end
    return clamp(w, 0.05, 0.98)
end

local function compute_pressure(snap, willingness)
    local lpm = snap.losses_per_min or 0
    local loss_term = clamp(lpm / 3.0, 0, 1.0) * 0.55
    -- Down-weight passive standoff tanks (0 contest, <0.2 losses/min) so solo tank bait cannot trip yield.
    local passive_tank = snap.tank_threat and snap.forward_contested ~= true and lpm < 0.2
    local tank_term = snap.tank_threat and (passive_tank and 0.15 or 0.35) or 0
    local contest_term = snap.forward_contested and 0.25 or 0
    return clamp((loss_term + tank_term + contest_term) * (0.60 + 0.65 * willingness), 0, 1.5)
end

local function decide_post_yield(data, persona, snap, willingness, pressure)
    local can_arty = snap.arty_ready and snap.supply >= data.def_arty_min_supply
    local can_retake = snap.reserves >= persona.retake_min_reserves
        and not snap.tank_threat
        and snap.arty_prep_done
        and snap.elapsed_since_yield >= persona.retake_delay_s
    if can_retake then
        return {
            action = 'COUNTERATTACK',
            stop_feeding = false,
            fire_arty = can_arty,
            allow_bomber = false,
            willingness = willingness,
            pressure = pressure,
            reason = 'prep_reserves_ready',
        }
    end
    local stale_quiet = (snap.elapsed_since_yield or 0) >= (data.yield_decay_s or 60)
        and snap.forward_contested ~= true
        and (snap.losses_per_min or 0) <= 0.1
    if stale_quiet or snap.other_sector_bleeding == true then
        return {
            action = 'HOLD',
            stop_feeding = false,
            fire_arty = false,
            allow_bomber = false,
            willingness = willingness,
            pressure = pressure,
            reason = 'release_stale_yield',
        }
    end
    return {
        action = 'HOLD_REAR_KILLBOX',
        stop_feeding = true,
        fire_arty = can_arty,
        allow_bomber = false,
        willingness = willingness,
        pressure = pressure,
        reason = 'shell_yielded_sector',
    }
end

---Evaluate the 3-step reserve-scaled yield-ground defence decision.
---@param data V2EnemyCommanderData
---@param persona V2PersonaSpec
---@param snap V2DefenseSnapshot
---@return V2DefenseDecision
function M.decide_defense(data, persona, snap)
    local willingness = M.effective_willingness(data, persona, snap.reserves)
    local pressure = compute_pressure(snap, willingness)
    if snap.yielded then
        return decide_post_yield(data, persona, snap, willingness, pressure)
    end
    local can_arty = snap.arty_ready and snap.supply >= data.def_arty_min_supply
    if pressure >= data.withdraw_pressure then
        if not snap.has_prepared_rear then
            return {
                action = 'HOLD_NO_REAR',
                stop_feeding = true,
                fire_arty = can_arty,
                allow_bomber = false,
                willingness = willingness,
                pressure = pressure,
                reason = 'no_prepared_rear',
            }
        end
        return {
            action = 'YIELD_TO_NEXT_LINE',
            stop_feeding = true,
            fire_arty = can_arty,
            allow_bomber = false,
            willingness = willingness,
            pressure = pressure,
            reason = snap.tank_threat and 'armor_and_loss_yield' or 'loss_pressure_yield',
        }
    end
    if pressure >= data.stop_feed_pressure then
        return {
            action = 'STOP_FEEDING',
            stop_feeding = true,
            fire_arty = can_arty,
            allow_bomber = false,
            willingness = willingness,
            pressure = pressure,
            reason = 'stop_reinforcing_doomed_line',
        }
    end
    return {
        action = 'HOLD',
        stop_feeding = false,
        fire_arty = false,
        allow_bomber = false,
        willingness = willingness,
        pressure = pressure,
        reason = 'line_stable',
    }
end

---Validate stored tactical enemy commander state for V2/Core and V2/Store.
---@param state V2EnemyCommanderState
---@param cfg V2EnemyCommanderData
---@param round integer
---@param util V2Util
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or round ~= 0 or not M.valid_personas(cfg) then
        return false
    end
    for k, v in pairs(state) do
        local expect = STATE_KEYS[k]
        if expect == nil or type(v) ~= expect then
            return false
        end
    end
    if next(state) == nil then
        return true
    end
    if state.persona_id ~= nil and M.get_persona(cfg, state.persona_id) == nil then
        return false
    end
    if state.live_ticks ~= nil and not util.integer(state.live_ticks, 0, 1000000) then
        return false
    end
    if state.allow_bomber == true then
        return false
    end
    return true
end

local function fallback_num(v, default)
    return v ~= nil and v or default
end

local function base_state(state, persona_id, willingness)
    return {
        persona_id = persona_id,
        yielded = state.yielded == true,
        yielded_trench_id = state.yielded_trench_id,
        yielded_x = state.yielded_x,
        yielded_y = state.yielded_y,
        arty_prep_done = state.arty_prep_done == true,
        live_ticks = fallback_num(state.live_ticks, 0),
        yield_tick = fallback_num(state.yield_tick, 0),
        last_reserves = fallback_num(state.last_reserves, -1),
        last_field_count = fallback_num(state.last_field_count, -1),
        last_field_hp = fallback_num(state.last_field_hp, -1),
        losses_per_min = fallback_num(state.losses_per_min, 0),
        last_pressure = fallback_num(state.last_pressure, 0),
        last_willingness = fallback_num(state.last_willingness, willingness),
        allow_bomber = false,
    }
end

local function step_select(state, payload, cfg)
    local forced = type(payload) == 'table' and payload.forced_persona or nil
    local reselect = type(payload) == 'table' and payload.reselect == true
    local spec = M.get_persona(cfg, forced)
    if not spec and not reselect and state.persona_id ~= nil then
        spec = M.get_persona(cfg, state.persona_id)
    end
    if not spec then
        local seed = math.floor(type(payload) == 'table' and tonumber(payload.seed) or 1916)
        spec = M.select_persona(cfg, seed, state.persona_id)
    end
    return base_state(state, spec.id, spec.yield_willingness), {}
end

local function step_arty_fired(state)
    local next_state = {}
    for k, v in pairs(state) do
        next_state[k] = v
    end
    if next_state.yielded == true then
        next_state.arty_prep_done = true
    end
    return next_state, {}
end

local function apply_yield_transition(next_state, decision, payload)
    if
        decision.action == 'YIELD_TO_NEXT_LINE'
        and type(payload.fwd_id) == 'number'
        and type(payload.fwd_x) == 'number'
        and type(payload.fwd_y) == 'number'
    then
        next_state.yielded = true
        next_state.yielded_trench_id = payload.fwd_id
        next_state.yielded_x = payload.fwd_x
        next_state.yielded_y = payload.fwd_y
        next_state.yield_tick = next_state.live_ticks
        next_state.arty_prep_done = false
    elseif decision.action == 'COUNTERATTACK' or decision.reason == 'release_stale_yield' then
        next_state.yielded = false
        next_state.yielded_trench_id = nil
        next_state.yielded_x = nil
        next_state.yielded_y = nil
        next_state.arty_prep_done = false
    end
end

local function step_defense(state, payload, cfg)
    assert(type(payload) == 'table', 'missing defense snapshot')
    local persona = M.get_persona(cfg, state.persona_id) or M.select_persona(cfg, 1916, nil)
    local decision = M.decide_defense(cfg, persona, payload)
    local next_state = base_state(state, persona.id, decision.willingness)
    next_state.yielded = payload.yielded == true
    next_state.arty_prep_done = payload.arty_prep_done == true
    next_state.live_ticks = fallback_num(payload.live_ticks, next_state.live_ticks + 1)
    next_state.last_reserves = fallback_num(payload.reserves, next_state.last_reserves)
    next_state.last_field_count = fallback_num(payload.field_count, next_state.last_field_count)
    next_state.last_field_hp = fallback_num(payload.field_hp, next_state.last_field_hp)
    next_state.losses_per_min = fallback_num(payload.losses_per_min, 0)
    next_state.last_pressure = decision.pressure
    next_state.last_willingness = decision.willingness
    next_state.last_action = decision.action
    next_state.fire_arty = decision.fire_arty
    next_state.stop_feeding = decision.stop_feeding
    apply_yield_transition(next_state, decision, payload)
    return next_state, {}
end

---Pure V2/Core reducer step for `ai_select`, `ai_defense`, and `ai_arty_fired` at round 0.
---@param state V2EnemyCommanderState
---@param event V2EnemyCommanderEvent
---@param cfg V2EnemyCommanderData
---@return V2EnemyCommanderState, table
function M.step(state, event, cfg)
    assert(event.round == 0, 'tactical enemy commander requires round 0')
    if event.kind == 'ai_select' then
        return step_select(state, event.payload, cfg)
    end
    if event.kind == 'ai_arty_fired' then
        return step_arty_fired(state)
    end
    return step_defense(state, event.payload, cfg)
end

return M
