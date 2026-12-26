-- Stage 4 Pure Reducer: general_personas (Four Locked-Pole Personas, Seeded PRNG & Habit Decay).
-- Deterministic, Save/Load-clean Lua 5.1 (`{ id, version, events, valid, step }`):
-- zero engine calls, zero `math.random`, zero `Misc.GetDifficulty`, zero stat cheats,
-- bounded `[0.85, 1.30]` decaying player-habit weights, and verified 6/6 distinct locked poles.

---@class V2GeneralPersonasState: V2RuleState
---@field schema? integer
---@field persona_id? string
---@field prev_excluded? string
---@field scope? string
---@field theater_posture? string
---@field habit_tag? string
---@field prng_state? integer
---@field selections_count? integer
---@field observations? integer
---@field weights? table<string, number>
---@field p_weights? table<string, number>

---@class V2GeneralPersonasEvent: V2Event
---@field payload? table

local M = {
    id = 'general_personas',
    version = 1,
    events = {
        persona_select = true,
        habit_observe = true,
        habit_decay = true,
    },
}

-- Park-Miller Lehmer PRNG (2147483646 * 48271 = 1.036e14 < 2^53): exact in IEEE-754 Lua doubles.
local PRNG_MOD = 2147483647
local PRNG_MUL = 48271

local WEIGHT_KEYS = { 'doctrine_w', 'axis_w', 'wire_breach_w', 'tech_w' }
local POLE_KEYS = { 'trench_posture', 'counterattack_style', 'fire_support_focus', 'sector_concentration' }
local STATE_KEYS = {
    schema = 'number',
    persona_id = 'string',
    prev_excluded = 'string',
    scope = 'string',
    theater_posture = 'string',
    habit_tag = 'string',
    prng_state = 'number',
    selections_count = 'number',
    observations = 'number',
    weights = 'table',
    p_weights = 'table',
}

local function clamp(v, lo, hi)
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function is_finite(v)
    return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge
end

local function bounds(cfg)
    local inv = type(cfg) == 'table' and type(cfg.invariants) == 'table' and cfg.invariants or {}
    return inv.habit_weight_min or 0.85, inv.habit_weight_max or 1.30, inv.habit_decay or 0.85
end

---Advance deterministic 31-bit Park-Miller PRNG state, returning `(next_state, unit_float)`.
---@param seed integer?
---@return integer, number
function M.prng_step(seed)
    local s = math.floor(math.abs(tonumber(seed) or 1)) % (PRNG_MOD - 1)
    if s < 1 then
        s = 1
    end
    local nxt = (s * PRNG_MUL) % PRNG_MOD
    if nxt < 1 then
        nxt = 1
    end
    return nxt, (nxt - 1) / (PRNG_MOD - 1)
end

local function mix_seed(base_seed, faction_code, region, battle_idx, turn_idx, prev_prng)
    local acc = (math.floor(math.abs(base_seed)) % (PRNG_MOD - 1)) + 1
    local inputs = { faction_code, region, battle_idx, turn_idx, prev_prng }
    for i = 1, #inputs do
        local v = math.floor(math.abs(tonumber(inputs[i]) or 0))
        acc = M.prng_step(acc + (v % 1000003) + i * 7919)
    end
    return acc
end

local function count_pole_diffs(a, b)
    local diffs = 0
    for i = 1, #POLE_KEYS do
        local k = POLE_KEYS[i]
        if a[k] ~= b[k] then
            diffs = diffs + 1
        end
    end
    return diffs
end

local function valid_invariants(inv)
    if type(inv) ~= 'table' then
        return false
    end
    return inv.persona_margin == 0.15
        and inv.habit_weight_min == 0.85
        and inv.habit_weight_max == 1.30
        and inv.allow_def_bomber == false
        and inv.damage_mult == 1.0
        and inv.health_mult == 1.0
        and inv.supply_mult == 1.0
end

local function valid_spec(id, spec, lo, hi)
    if type(spec) ~= 'table' or spec.id ~= id or spec.allow_def_bomber ~= false then
        return false
    end
    if type(spec.locked_poles) ~= 'table' or type(spec.fire_prefs) ~= 'table' or #spec.fire_prefs < 2 then
        return false
    end
    for i = 1, #POLE_KEYS do
        if type(spec.locked_poles[POLE_KEYS[i]]) ~= 'string' or spec.locked_poles[POLE_KEYS[i]] == '' then
            return false
        end
    end
    if type(spec.strategic_buildings) == 'table' then
        for _, mult in pairs(spec.strategic_buildings) do
            if not is_finite(mult) or mult < lo or mult > hi then
                return false
            end
        end
    end
    return true
end

---Verify all 4 locked personas exist, carry zero stat cheats, and differ across all 6/6 pairs.
---@param cfg V2GeneralPersonasData
---@return boolean
function M.valid_personas(cfg)
    if type(cfg) ~= 'table' or type(cfg.order) ~= 'table' or #cfg.order ~= 4 then
        return false
    end
    if not valid_invariants(cfg.invariants) or type(cfg.personas) ~= 'table' then
        return false
    end
    local lo, hi = bounds(cfg)
    for i = 1, 4 do
        if not valid_spec(cfg.order[i], cfg.personas[cfg.order[i]], lo, hi) then
            return false
        end
    end
    for i = 1, 3 do
        local pi = cfg.personas[cfg.order[i]]
        for j = i + 1, 4 do
            local pj = cfg.personas[cfg.order[j]]
            if count_pole_diffs(pi.locked_poles, pj.locked_poles) < 2 then
                return false
            end
            if pi.fire_prefs[1] == pj.fire_prefs[1] then
                return false
            end
        end
    end
    return true
end

local function default_weights()
    return { doctrine_w = 1.0, axis_w = 1.0, wire_breach_w = 1.0, tech_w = 1.0 }
end

local function default_p_weights(order)
    local out = {}
    for i = 1, #order do
        out[order[i]] = 1.0
    end
    return out
end

local function copy_clamped_map(src, keys, lo, hi)
    local out = {}
    local tbl = type(src) == 'table' and src or {}
    for i = 1, #keys do
        local k = keys[i]
        local v = tonumber(tbl[k])
        out[k] = clamp(v ~= nil and v or 1.0, lo, hi)
    end
    return out
end

local function valid_weight_map(tbl, keys, lo, hi)
    if type(tbl) ~= 'table' then
        return false
    end
    local allowed = {}
    for i = 1, #keys do
        local k = keys[i]
        allowed[k] = true
        local v = tbl[k]
        if not is_finite(v) or v < lo - 1e-9 or v > hi + 1e-9 then
            return false
        end
    end
    for k in pairs(tbl) do
        if not allowed[k] then
            return false
        end
    end
    return true
end

local function valid_state_types(state)
    for k, v in pairs(state) do
        local expect = STATE_KEYS[k]
        if expect == nil or type(v) ~= expect then
            return false
        end
    end
    return true
end

local function valid_state_ranges(state, cfg, util)
    local lo, hi = bounds(cfg)
    if state.persona_id ~= nil and cfg.personas[state.persona_id] == nil then
        return false
    end
    local ints_ok = (state.selections_count == nil or util.integer(state.selections_count, 0, 100000))
        and (state.observations == nil or util.integer(state.observations, 0, 100000))
        and (state.prng_state == nil or util.integer(state.prng_state, 1, PRNG_MOD - 1))
    if not ints_ok then
        return false
    end
    local w_ok = state.weights == nil or valid_weight_map(state.weights, WEIGHT_KEYS, lo, hi)
    local pw_ok = state.p_weights == nil or valid_weight_map(state.p_weights, cfg.order, lo, hi)
    return w_ok and pw_ok
end

---@param state V2GeneralPersonasState
---@param cfg V2GeneralPersonasData
---@param round integer
---@param util V2Util
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or type(util) ~= 'table' or not M.valid_personas(cfg) then
        return false
    end
    if not util.integer(round, 0, 1000) or not valid_state_types(state) then
        return false
    end
    return next(state) == nil or valid_state_ranges(state, cfg, util)
end

local function decay_value(v, decay, lo, hi)
    local next_v = 1.0 + (v - 1.0) * decay
    if math.abs(next_v - 1.0) < 0.002 then
        next_v = 1.0
    end
    return clamp(next_v, lo, hi)
end

local function blend_value(cur, target, decay, lo, hi)
    local decayed = 1.0 + (cur - 1.0) * decay
    local nudged = decayed + (target - decayed) * 0.45
    return clamp(nudged, lo, hi)
end

local function resolve_kept_persona(prev, cfg)
    if prev.persona_id ~= nil and cfg.personas[prev.persona_id] ~= nil then
        return prev.persona_id
    end
    return cfg.order[1]
end

local function pick_opt(a, b, fallback)
    if a ~= nil then
        return a
    end
    if b ~= nil then
        return b
    end
    return fallback
end

local function make_state(cfg, prev, fields)
    return {
        schema = cfg.schema,
        persona_id = fields.persona_id or resolve_kept_persona(prev, cfg),
        prev_excluded = tostring(pick_opt(fields.prev_excluded, prev.prev_excluded, 'none')),
        scope = tostring(pick_opt(fields.scope, prev.scope, 'adaptive')),
        theater_posture = tostring(pick_opt(fields.theater_posture, prev.theater_posture, 'balanced')),
        habit_tag = tostring(pick_opt(fields.habit_tag, prev.habit_tag, 'balanced')),
        prng_state = pick_opt(fields.prng_state, prev.prng_state, 1916),
        selections_count = pick_opt(fields.selections_count, prev.selections_count, 0),
        observations = pick_opt(fields.observations, prev.observations, 0),
        weights = fields.weights,
        p_weights = fields.p_weights,
    }
end

local function blend_habit_maps(prev, target, cfg, lo, hi, decay)
    local cur_w = copy_clamped_map(prev.weights, WEIGHT_KEYS, lo, hi)
    local cur_pw = copy_clamped_map(prev.p_weights, cfg.order, lo, hi)
    local next_w, next_pw = {}, {}
    local pmult = type(target.persona_mult) == 'table' and target.persona_mult or {}
    for i = 1, #WEIGHT_KEYS do
        local k = WEIGHT_KEYS[i]
        next_w[k] = blend_value(cur_w[k], target[k] or 1.0, decay, lo, hi)
    end
    for i = 1, #cfg.order do
        local pid = cfg.order[i]
        next_pw[pid] = blend_value(cur_pw[pid], pmult[pid] or 1.0, decay, lo, hi)
    end
    return next_w, next_pw
end

local function step_habit_observe(prev, payload, cfg)
    local lo, hi, decay = bounds(cfg)
    local tag = type(payload.habit) == 'string' and cfg.habits[payload.habit] and payload.habit or 'balanced'
    local target = cfg.habits[tag] or cfg.habits.balanced
    local next_w, next_pw = blend_habit_maps(prev, target, cfg, lo, hi, decay)
    return make_state(cfg, prev, {
        habit_tag = tag,
        observations = math.min(99999, (prev.observations or 0) + 1),
        weights = next_w,
        p_weights = next_pw,
    })
end

local function step_habit_decay(prev, cfg)
    local lo, hi, decay = bounds(cfg)
    local cur_w = copy_clamped_map(prev.weights, WEIGHT_KEYS, lo, hi)
    local cur_pw = copy_clamped_map(prev.p_weights, cfg.order, lo, hi)
    local next_w, next_pw = {}, {}
    local max_dev = 0
    for i = 1, #WEIGHT_KEYS do
        local k = WEIGHT_KEYS[i]
        next_w[k] = decay_value(cur_w[k], decay, lo, hi)
        max_dev = math.max(max_dev, math.abs(next_w[k] - 1.0))
    end
    for i = 1, #cfg.order do
        local pid = cfg.order[i]
        next_pw[pid] = decay_value(cur_pw[pid], decay, lo, hi)
        max_dev = math.max(max_dev, math.abs(next_pw[pid] - 1.0))
    end
    return make_state(cfg, prev, {
        habit_tag = max_dev < 0.02 and 'balanced' or tostring(prev.habit_tag or 'balanced'),
        weights = next_w,
        p_weights = next_pw,
    })
end

local function resolve_posture(payload)
    local p = tostring(payload.theater_posture or '')
    if p == 'underdog' or p == 'dominant' or p == 'balanced' then
        return p
    end
    local ratio = tonumber(payload.force_ratio)
    local nw_delta = tonumber(payload.nw_delta) or 0
    if (ratio ~= nil and ratio < 0.85) or nw_delta < -35 then
        return 'underdog'
    end
    if (ratio ~= nil and ratio > 1.15) or nw_delta > 35 then
        return 'dominant'
    end
    return 'balanced'
end

local POSTURE_BONUS = {
    underdog = {
        IRON_BASTION = 1.25,
        OPERATIONAL_OPPORTUNIST = 1.20,
        ELASTIC_COUNTERPUNCHER = 1.05,
        SIEGE_BREAKER = 0.85,
    },
    dominant = {
        SIEGE_BREAKER = 1.25,
        ELASTIC_COUNTERPUNCHER = 1.20,
        OPERATIONAL_OPPORTUNIST = 1.00,
        IRON_BASTION = 0.85,
    },
    balanced = {
        IRON_BASTION = 1.00,
        ELASTIC_COUNTERPUNCHER = 1.00,
        OPERATIONAL_OPPORTUNIST = 1.00,
        SIEGE_BREAKER = 1.00,
    },
}

local function pick_weighted_persona(order, p_weights, posture, excl_id, exclude_prev, roll_u)
    local p_bonus = POSTURE_BONUS[posture] or POSTURE_BONUS.balanced
    local cands = {}
    local total = 0
    for i = 1, #order do
        local pid = order[i]
        if (not exclude_prev) or pid ~= excl_id or #order <= 1 then
            local w = math.max(0.1, (p_weights[pid] or 1.0) * (p_bonus[pid] or 1.0))
            cands[#cands + 1] = { id = pid, w = w }
            total = total + w
        end
    end
    local target = roll_u * total
    local acc = 0
    for i = 1, #cands do
        acc = acc + cands[i].w
        if target < acc then
            return cands[i].id
        end
    end
    return cands[#cands].id
end

local function resolve_faction_code(faction)
    local f = tostring(faction or '')
    return (f == 'Allies' or f == 'Faction1') and 11 or 12
end

local function next_selection_roll(prev, payload, sel_cnt)
    local mixed = mix_seed(
        tonumber(payload.seed) or 1916,
        resolve_faction_code(payload.faction),
        tonumber(payload.region) or 0,
        tonumber(payload.battle_index) or sel_cnt,
        tonumber(payload.turn_index) or 0,
        prev.prng_state or 1916
    )
    return M.prng_step(mixed)
end

local function step_select(prev, payload, cfg)
    local lo, hi = bounds(cfg)
    local cur_w = copy_clamped_map(prev.weights or default_weights(), WEIGHT_KEYS, lo, hi)
    local cur_pw = copy_clamped_map(prev.p_weights or default_p_weights(cfg.order), cfg.order, lo, hi)
    local scope = tostring(payload.scope or 'adaptive')
    local posture = resolve_posture(payload)
    local sel_cnt = math.min(99999, (prev.selections_count or 0) + 1)

    local forced = payload.force_persona
    if type(forced) == 'string' and cfg.personas[forced] ~= nil then
        return make_state(cfg, prev, {
            persona_id = forced,
            prev_excluded = 'none',
            scope = 'forced',
            theater_posture = posture,
            selections_count = sel_cnt,
            weights = cur_w,
            p_weights = cur_pw,
        })
    end

    local prev_id = tostring(pick_opt(payload.prev_persona, prev.persona_id, 'none'))
    local next_prng, roll_u = next_selection_roll(prev, payload, sel_cnt)
    local exclude_prev = payload.exclude_prev == true or scope == 'adaptive'
    local chosen = pick_weighted_persona(cfg.order, cur_pw, posture, prev_id, exclude_prev, roll_u)

    return make_state(cfg, prev, {
        persona_id = chosen,
        prev_excluded = (exclude_prev and prev_id ~= 'none') and prev_id or 'none',
        scope = scope,
        theater_posture = posture,
        prng_state = next_prng,
        selections_count = sel_cnt,
        weights = cur_w,
        p_weights = cur_pw,
    })
end

---Return the ordered fire-support preference list for a persona (used within the 15% margin).
---@param cfg V2GeneralPersonasData
---@param persona_id string?
---@return string[]?
function M.get_fire_prefs(cfg, persona_id)
    local spec = type(cfg) == 'table'
        and type(cfg.personas) == 'table'
        and persona_id
        and cfg.personas[persona_id]
    return type(spec) == 'table' and spec.fire_prefs or nil
end

local function persona_attack_spec(cfg, state)
    local pid = type(state) == 'table' and state.persona_id or nil
    local spec = pid and type(cfg.personas) == 'table' and cfg.personas[pid] or nil
    local atk = type(spec) == 'table' and type(spec.attack) == 'table' and spec.attack or {}
    local w = type(state) == 'table' and type(state.weights) == 'table' and state.weights or {}
    return atk, w
end

---Return bounded tactical attack doctrine modifiers combining persona and decaying habit weights.
---@param cfg V2GeneralPersonasData
---@param state V2GeneralPersonasState?
---@return table
function M.get_attack_modifiers(cfg, state)
    local lo, hi = bounds(cfg)
    local inv = type(cfg) == 'table' and type(cfg.invariants) == 'table' and cfg.invariants or {}
    local atk, w = persona_attack_spec(cfg, state)
    return {
        axis_cp_mult = clamp((atk.axis_cp_mult or 1.0) * (w.axis_w or 1.0), lo, hi),
        axis_concrete_avoid_mult = clamp((atk.axis_concrete_avoid_mult or 1.0) * (w.doctrine_w or 1.0), lo, hi),
        wire_breach_weight = clamp((atk.wire_breach_weight or 1.0) * (w.wire_breach_w or 1.0), lo, hi),
        call_off_loss_mult = clamp(
            atk.call_off_loss_mult or 1.0,
            inv.call_off_mult_min or 0.90,
            inv.call_off_mult_max or 1.15
        ),
    }
end

---Classify fog-legal tactical enemy observations into a Stage 4 habit tag.
---Inputs MUST be counted strictly from revealed static works (`StartsPreviouslyRevealed`),
---LOS-spotted enemies, and the AI's own observed losses (never hidden enemy units).
---@param obs table?
---@return string
function M.classify_tactical_habit(obs)
    local o = type(obs) == 'table' and obs or {}
    local wire = tonumber(o.wire_count) or 0
    local concrete = tonumber(o.concrete_count) or 0
    local close_spotted = tonumber(o.close_spotted) or 0
    local losses = tonumber(o.battle_losses) or 0
    if wire >= 3 or concrete >= 3 then
        return 'fortified_turtling'
    end
    if close_spotted >= 3 then
        return 'reckless_flank_rush'
    end
    if losses >= 4.0 then
        return 'attrition_grind'
    end
    return 'balanced'
end

---Classify fog-legal owned-region campaign signals into a Stage 4 habit tag.
---@param obs table?
---@return string
function M.classify_strategic_habit(obs)
    local o = type(obs) == 'table' and obs or {}
    local attacked = tonumber(o.attacked_regions) or 0
    local front = tonumber(o.front_count) or 0
    local high_fat = tonumber(o.high_fatigue_regions) or 0
    if attacked >= 2 then
        return 'reckless_flank_rush'
    end
    if high_fat >= 2 then
        return 'attrition_grind'
    end
    if front >= 3 and attacked == 0 then
        return 'fortified_turtling'
    end
    return 'balanced'
end

local function building_weight(cfg, persona_id, category)
    local spec = type(cfg.personas) == 'table' and cfg.personas[persona_id] or nil
    local bmap = type(spec) == 'table'
            and type(spec.strategic_buildings) == 'table'
            and spec.strategic_buildings
        or nil
    return bmap and tonumber(bmap[category]) or nil
end

---Return true iff `persona_id` holds the strictly highest strategic building weight for `category`
---among all defined personas (used to prove a persona-unique strategic preference choice).
---@param cfg V2GeneralPersonasData
---@param persona_id string?
---@param category string?
---@return boolean
function M.is_unique_building_signature(cfg, persona_id, category)
    if type(cfg) ~= 'table' or not persona_id or not category then
        return false
    end
    local own_w = building_weight(cfg, persona_id, category)
    if own_w == nil or own_w <= 1.0 then
        return false
    end
    for i = 1, #cfg.order do
        local other_id = cfg.order[i]
        if other_id ~= persona_id and (building_weight(cfg, other_id, category) or 1.0) >= own_w then
            return false
        end
    end
    return true
end

---Return bounded `[0.85, 1.30]` strategic building multiplier for a persona + habit state.
---@param cfg V2GeneralPersonasData
---@param state V2GeneralPersonasState?
---@param category string?
---@return number
function M.get_strategic_building_mult(cfg, state, category)
    local lo, hi = bounds(cfg)
    local pid = type(state) == 'table' and state.persona_id or nil
    local spec = pid and cfg.personas and cfg.personas[pid] or nil
    local bmap = type(spec) == 'table'
            and type(spec.strategic_buildings) == 'table'
            and spec.strategic_buildings
        or {}
    local base = (category and bmap[category]) or 1.0
    local w = type(state) == 'table' and type(state.weights) == 'table' and state.weights or {}
    -- Dampen habit doctrine_w so distinct persona building weights (1.20 vs 1.25) do not hit the 1.30 cap.
    local dw = 1.0 + ((w.doctrine_w or 1.0) - 1.0) * 0.25
    return clamp(base * dw, lo, hi)
end

---@param state V2GeneralPersonasState
---@param event V2GeneralPersonasEvent
---@param cfg V2GeneralPersonasData
---@return V2GeneralPersonasState, table[]
function M.step(state, event, cfg)
    local prev = type(state) == 'table' and state or {}
    local payload = type(event) == 'table' and type(event.payload) == 'table' and event.payload or {}
    if event.kind == 'habit_observe' then
        return step_habit_observe(prev, payload, cfg), {}
    end
    if event.kind == 'habit_decay' then
        return step_habit_decay(prev, cfg), {}
    end
    return step_select(prev, payload, cfg), {}
end

return M
