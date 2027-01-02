-- Pure deterministic V2 mechanic reducer for AI Cheat settings (`V2/Mechanics/ai_cheats.lua`).
-- Persists per-campaign cheat choices inside `V2/Store` (SaveLoad.lua-safe plain values),
-- resolves delta-on-stock overrides against untouched stock GameConstants multipliers (omitting
-- every default/no-op field so default campaigns return `{}` and add zero util.copy nodes),
-- and encodes/decodes compact ASCII packets for Strategic -> Tactical cross-VM handoff.

local M = {
    id = 'ai_cheats',
    version = 1,
    events = {
        cheat_init = true,
        cheat_set = true,
        cheat_sync = true,
        cheat_applied = true,
    },
}

local BOOL_KEYS = {
    free_vision = true,
    free_tech = true,
    relaxed_limits = true,
    fast_reinforce = true,
}

local ENUM_KEYS = {
    gold_bonus = true,
    supply_bonus = true,
    health_bonus = true,
    damage_bonus = true,
}

local ORDERED_KEYS = {
    'gold_bonus',
    'supply_bonus',
    'health_bonus',
    'damage_bonus',
    'free_vision',
    'free_tech',
    'relaxed_limits',
    'fast_reinforce',
}

local DELTA_EPS = 1e-6
local MAX_NONCE = 2147483646

local function clamp_difficulty(d)
    local n = tonumber(d)
    if n == nil then
        return 2
    end
    n = math.floor(n)
    if n < 0 then
        return 0
    end
    if n > 4 then
        return 4
    end
    return n
end

local function is_valid_choice(key, val, cfg)
    if BOOL_KEYS[key] then
        return type(val) == 'boolean'
    end
    if ENUM_KEYS[key] then
        local allowed = cfg and cfg.valid_enums and cfg.valid_enums[key]
        return type(val) == 'string' and allowed ~= nil and allowed[val] == true
    end
    return false
end

local function copy_values(src, cfg)
    local out = {}
    local defaults = (cfg and cfg.defaults) or {}
    local tbl = type(src) == 'table' and src or {}
    for i = 1, #ORDERED_KEYS do
        local k = ORDERED_KEYS[i]
        local v = tbl[k]
        out[k] = is_valid_choice(k, v, cfg) and v or defaults[k]
    end
    return out
end

local function is_valid_applied_delta(n)
    return type(n) == 'number' and n == n and n >= 0.25 and n <= 4.0
end

local function default_applied_delta(st, key)
    local v = type(st) == 'table' and st[key] or nil
    return is_valid_applied_delta(v) and v or 1.0
end

local function is_valid_int_range(n, lo, hi)
    return type(n) == 'number' and n >= lo and (hi == nil or n <= hi) and math.floor(n) == n
end

local function int_or_zero(st, key, hi)
    if type(st) == 'table' and is_valid_int_range(st[key], 0, hi) then
        return st[key]
    end
    return 0
end

local function clone_state(st, cfg)
    local tbl = type(st) == 'table' and st or {}
    return {
        schema = tbl.schema or (cfg and cfg.schema) or 1,
        initialized = tbl.initialized == true,
        difficulty = clamp_difficulty(tbl.difficulty or 2),
        kv_seq = int_or_zero(tbl, 'kv_seq', nil),
        campaign_nonce = int_or_zero(tbl, 'campaign_nonce', MAX_NONCE),
        applied_gold_delta = default_applied_delta(tbl, 'applied_gold_delta'),
        applied_supply_delta = default_applied_delta(tbl, 'applied_supply_delta'),
        values = copy_values(tbl.values, cfg),
    }
end

---Expose canonical ordered setting keys (read-only copy).
---@return string[]
function M.ordered_keys()
    local out = {}
    for i = 1, #ORDERED_KEYS do
        out[i] = ORDERED_KEYS[i]
    end
    return out
end

---Return true iff at least one stock-scaled enum differs from `'preset'`.
---@param state table?
---@param cfg table
---@return boolean
function M.has_stock_override(state, cfg)
    local vals = (type(state) == 'table' and type(state.values) == 'table') and state.values
        or (cfg and cfg.defaults)
        or {}
    for k in pairs(ENUM_KEYS) do
        local v = vals[k]
        if type(v) == 'string' and v ~= 'preset' then
            return true
        end
    end
    return false
end

local function valid_values_table(values, cfg)
    if type(values) ~= 'table' then
        return false
    end
    for k, v in pairs(values) do
        if not is_valid_choice(k, v, cfg) then
            return false
        end
    end
    return true
end

local function valid_optional_delta(v)
    return v == nil or is_valid_applied_delta(v)
end

---Validate persisted plain state on every step and save reload (`V2/Store.lua` contract).
---@param state table
---@param cfg table
---@param round integer
---@param util table
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or type(cfg) ~= 'table' or type(util) ~= 'table' then
        return false
    end
    if not is_valid_int_range(round, 0, nil) then
        return false
    end
    if next(state) == nil then
        return true
    end
    if state.schema ~= cfg.schema or type(state.initialized) ~= 'boolean' then
        return false
    end
    if
        not valid_optional_delta(state.applied_gold_delta)
        or not valid_optional_delta(state.applied_supply_delta)
        or (state.kv_seq ~= nil and not is_valid_int_range(state.kv_seq, 0, nil))
        or (state.campaign_nonce ~= nil and not is_valid_int_range(state.campaign_nonce, 0, MAX_NONCE))
    then
        return false
    end
    return is_valid_int_range(state.difficulty, 0, 4) and valid_values_table(state.values, cfg)
end

local function apply_applied_deltas(next_st, p)
    if is_valid_applied_delta(p.gold_delta) then
        next_st.applied_gold_delta = p.gold_delta
    end
    if is_valid_applied_delta(p.supply_delta) then
        next_st.applied_supply_delta = p.supply_delta
    end
end

local function copy_valid_choices_into(dst, src, cfg)
    if type(src) ~= 'table' then
        return
    end
    for i = 1, #ORDERED_KEYS do
        local k = ORDERED_KEYS[i]
        local v = src[k]
        if is_valid_choice(k, v, cfg) then
            dst[k] = v
        end
    end
end

local function step_init(next_st, p, cfg)
    if next_st.initialized and p.force ~= true then
        if next_st.campaign_nonce == 0 and is_valid_int_range(p.campaign_nonce, 1, MAX_NONCE) then
            next_st.campaign_nonce = p.campaign_nonce
        end
        return
    end
    next_st.difficulty = clamp_difficulty(p.difficulty)
    next_st.kv_seq = is_valid_int_range(p.kv_seq, 0, nil) and p.kv_seq or 0
    if is_valid_int_range(p.campaign_nonce, 0, MAX_NONCE) then
        next_st.campaign_nonce = p.campaign_nonce
    end
    copy_valid_choices_into(next_st.values, p.values, cfg)
    next_st.initialized = true
end

local function step_set(next_st, p, cfg)
    if p.difficulty ~= nil then
        next_st.difficulty = clamp_difficulty(p.difficulty)
    end
    if type(p.key) == 'string' and is_valid_choice(p.key, p.value, cfg) then
        next_st.values[p.key] = p.value
        next_st.kv_seq = next_st.kv_seq + 1
        next_st.initialized = true
    end
end

local function step_sync(next_st, p, cfg)
    local p_nonce = p.campaign_nonce
    local nonce_ok = next_st.campaign_nonce > 0
        and is_valid_int_range(p_nonce, 1, MAX_NONCE)
        and p_nonce == next_st.campaign_nonce
    if
        nonce_ok
        and is_valid_int_range(p.kv_seq, 0, nil)
        and p.kv_seq > next_st.kv_seq
        and type(p.values) == 'table'
    then
        if p.difficulty ~= nil then
            next_st.difficulty = clamp_difficulty(p.difficulty)
        end
        copy_valid_choices_into(next_st.values, p.values, cfg)
        next_st.kv_seq = p.kv_seq
        next_st.initialized = true
    end
end

---Pure state transition for `cheat_init`, `cheat_set`, `cheat_sync`, and `cheat_applied`.
---@param state table
---@param event table
---@param cfg table
---@return table, table[]
function M.step(state, event, cfg)
    local next_st = clone_state(state, cfg)
    local p = type(event) == 'table' and type(event.payload) == 'table' and event.payload or {}
    if event.kind == 'cheat_init' then
        step_init(next_st, p, cfg)
    elseif event.kind == 'cheat_set' then
        step_set(next_st, p, cfg)
    elseif event.kind == 'cheat_sync' then
        step_sync(next_st, p, cfg)
    elseif event.kind == 'cheat_applied' then
        apply_applied_deltas(next_st, p)
    end
    return next_st, {}
end

local function mult_to_pct(m)
    return math.floor(((m - 1.0) * 100.0) + 0.5)
end

local function compute_ratio_delta(choice, stock_mult, enum_mult)
    if type(choice) ~= 'string' or choice == 'preset' then
        return nil
    end
    local chosen = enum_mult and enum_mult[choice]
    if type(chosen) ~= 'number' or type(stock_mult) ~= 'number' or stock_mult <= 0 then
        return nil
    end
    local delta = chosen / stock_mult
    if math.abs(delta - 1.0) < DELTA_EPS then
        return nil
    end
    return delta
end

local function lookup_delta_gen(choice, stock_mult, enum_mult, gen_map)
    if type(choice) ~= 'string' or choice == 'preset' or type(gen_map) ~= 'table' then
        return nil
    end
    local chosen = enum_mult and enum_mult[choice]
    if type(chosen) ~= 'number' or type(stock_mult) ~= 'number' then
        return nil
    end
    local key = tostring(mult_to_pct(stock_mult)) .. ':' .. tostring(mult_to_pct(chosen))
    return gen_map[key]
end

local function resolve_bool_flags(out, vals)
    for k in pairs(BOOL_KEYS) do
        if vals[k] == true then
            out[k] = true
        end
    end
end

local function stock_row_for(cfg, state, difficulty)
    local raw = difficulty
    if raw == nil and type(state) == 'table' then
        raw = state.difficulty
    end
    local diff = clamp_difficulty(raw)
    return cfg.stock_mults and (cfg.stock_mults[diff] or cfg.stock_mults[2]) or nil
end

---Resolve delta-on-stock runtime AI cheat actions from saved choices + difficulty.
---Returns a flat table omitting all default/no-op/false fields (`{}` when everything is default).
---@param state table?
---@param difficulty integer?
---@param cfg table
---@return table
function M.resolve(state, difficulty, cfg)
    local out = {}
    if type(cfg) ~= 'table' then
        return out
    end
    local vals = (type(state) == 'table' and type(state.values) == 'table') and state.values
        or cfg.defaults
        or {}
    local stock = stock_row_for(cfg, state, difficulty)
    if type(stock) == 'table' then
        out.gold_delta = compute_ratio_delta(vals.gold_bonus, stock.gold, cfg.enum_mult)
        out.strat_supply_delta =
            compute_ratio_delta(vals.supply_bonus, stock.strat_supply_convert or 1.0, cfg.enum_mult)
        out.battle_supply_delta = compute_ratio_delta(vals.supply_bonus, stock.strat_supply, cfg.enum_mult)
        out.health_gen = lookup_delta_gen(vals.health_bonus, stock.health, cfg.enum_mult, cfg.health_delta_gens)
        out.damage_gen = lookup_delta_gen(vals.damage_bonus, stock.damage, cfg.enum_mult, cfg.damage_delta_gens)
    end
    resolve_bool_flags(out, vals)
    return out
end

---Encode plain campaign cheat state into a compact ASCII wire packet for cross-VM KV sync.
---@param state table
---@param cfg table
---@param src ('S'|'T')?
---@return string
function M.encode_kv(state, cfg, src)
    local st = clone_state(state, cfg)
    local tag = (src == 'T') and 'T' or 'S'
    local parts = {
        'CHEAT2',
        tostring(st.difficulty),
        tostring(st.kv_seq),
        tag,
        tostring(st.campaign_nonce),
    }
    for i = 1, #ORDERED_KEYS do
        local k = ORDERED_KEYS[i]
        parts[#parts + 1] = k .. '=' .. tostring(st.values[k])
    end
    return table.concat(parts, '|')
end

local function split_pipe(raw)
    local parts = {}
    local pos = 1
    while true do
        local idx = string.find(raw, '|', pos, true)
        if not idx then
            parts[#parts + 1] = string.sub(raw, pos)
            break
        end
        parts[#parts + 1] = string.sub(raw, pos, idx - 1)
        pos = idx + 1
    end
    return parts
end

local function parse_kv_entry(entry, values, cfg)
    local eq = string.find(entry, '=', 1, true)
    if not eq then
        return false
    end
    local k = string.sub(entry, 1, eq - 1)
    local raw_v = string.sub(entry, eq + 1)
    if values[k] ~= nil then
        return false
    end
    ---@type boolean|string
    local val = raw_v
    if BOOL_KEYS[k] then
        if raw_v == 'true' then
            val = true
        elseif raw_v == 'false' then
            val = false
        else
            return false
        end
    end
    if not is_valid_choice(k, val, cfg) then
        return false
    end
    values[k] = val
    return true
end

local function parse_kv_header(parts)
    local hdr = parts[1]
    if hdr == 'CHEAT2' and #parts == (#ORDERED_KEYS + 5) then
        local diff = tonumber(parts[2])
        local seq = tonumber(parts[3])
        local src = parts[4]
        local nonce = tonumber(parts[5])
        if
            is_valid_int_range(diff, 0, 4)
            and is_valid_int_range(seq, 0, nil)
            and (src == 'S' or src == 'T')
            and is_valid_int_range(nonce, 0, MAX_NONCE)
        then
            return diff, seq, src, nonce, 6
        end
        return nil
    end
    if hdr == 'CHEAT1' and #parts == (#ORDERED_KEYS + 2) then
        local diff = tonumber(parts[2])
        if is_valid_int_range(diff, 0, 4) then
            return diff, 0, 'S', 0, 3
        end
    end
    return nil
end

---Decode wire packet produced by `encode_kv` (`CHEAT2` or legacy `CHEAT1`); returns nil on malformed input.
---@param raw any
---@param cfg table
---@return table?
function M.decode_kv(raw, cfg)
    if type(raw) ~= 'string' or #raw == 0 or #raw > 512 then
        return nil
    end
    local parts = split_pipe(raw)
    local diff, seq, src, nonce, start_idx = parse_kv_header(parts)
    if diff == nil then
        return nil
    end
    local values = {}
    for i = start_idx, #parts do
        if not parse_kv_entry(parts[i], values, cfg) then
            return nil
        end
    end
    return {
        schema = (cfg and cfg.schema) or 1,
        initialized = true,
        difficulty = diff,
        kv_seq = seq,
        src = src,
        campaign_nonce = nonce,
        values = values,
    }
end

return M
