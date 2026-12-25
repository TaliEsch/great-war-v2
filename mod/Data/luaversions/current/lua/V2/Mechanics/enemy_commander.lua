-- Pure deterministic Stage 1 tactical AI rules: personas, reserve-scaled yield-ground defence,
-- defensive artillery killbox, zero defensive bombers, and fog-honest attack gating.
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

---@class V2DefenseDecision
---@field action 'HOLD'|'HOLD_NO_REAR'|'STOP_FEEDING'|'YIELD_TO_NEXT_LINE'|'HOLD_REAR_KILLBOX'|'COUNTERATTACK'
---@field stop_feeding boolean
---@field fire_arty boolean
---@field allow_bomber boolean
---@field willingness number
---@field pressure number
---@field reason string

---@class V2AttackSnapshot
---@field rallied integer
---@field spotted boolean
---@field free_vision boolean
---@field wire_dist? number

---@class V2AttackDecision
---@field launch_wave boolean
---@field allow_artillery boolean
---@field in_enemy_wire boolean

local M = {}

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
    local loss_term = clamp((snap.losses_per_min or 0) / 3.0, 0, 1.0) * 0.55
    local tank_term = snap.tank_threat and 0.35 or 0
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

---Evaluate coordinated assault gating and fog-honest shelling under Vision OFF.
---@param data V2EnemyCommanderData
---@param snap V2AttackSnapshot
---@return V2AttackDecision
function M.decide_attack(data, snap)
    local in_wire = type(snap.wire_dist) == 'number' and snap.wire_dist <= data.wire_radius
    return {
        launch_wave = snap.rallied >= data.min_attack_wave,
        allow_artillery = snap.free_vision or snap.spotted,
        in_enemy_wire = in_wire,
    }
end

return M
