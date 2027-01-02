-- Runtime-first unit capability resolver and modder trait registry for Great War V2.
-- Zero top-level `require` (receives `unit_traitsData` via `set_config(cfg)` or parameter).
-- Resolves every company through three layers:
--   1. Live engine introspection (`Is_Object_In_State`, `ObjectsToTrack`, `role_patterns`)
--   2. Stock non-introspectable traits (`unit_traitsData.lua`)
--   3. Runtime modder-registered traits (`register_traits`, e.g. Over the Top or third-party mods)
-- Static company capabilities are cached per object ID (O(1) per AI tick); moving-target
-- firing-range queries (`Is_Target_Within_Company_Firing_Range`) are NEVER cached across ticks.

local M = {}

local VALID_ROLES = {
    infantry = true,
    tank = true,
    artillery = true,
    support = true,
}

local VALID_SLOTS = {
    lead_wire = true,
    lead_assault = true,
    main = true,
    overwatch = true,
    reserve_trench = true,
}

local VALID_CLASSES = {
    line = true,
    assault = true,
    fire_support = true,
    wire_clear = true,
    sniper = true,
    tank = true,
    artillery = true,
    support = true,
}

local DEFAULT_CFG = {
    features = {},
    state_roles = {},
    tracked_roles = {},
    role_patterns = {},
    stock_traits = {},
}

local active_cfg = DEFAULT_CFG
local custom_traits = {}
local reserve_counters = {}
local startup_hooks = {}
local ran_startup_hooks = {}
local shared_cache = nil

---Bind the static `unit_traitsData` config table (called once by `V2_BestAI_Tactical.lua` or tests).
---@param cfg table?
function M.set_config(cfg)
    active_cfg = type(cfg) == 'table' and cfg or DEFAULT_CFG
end

---Bind a battle-scoped shared profile cache used automatically whenever callers omit `cache`.
---@param cache table?
function M.set_cache(cache)
    shared_cache = type(cache) == 'table' and cache or nil
end

---Clear all entries in the bound shared profile cache (if any).
function M.clear_cache()
    if type(shared_cache) == 'table' then
        for k in pairs(shared_cache) do
            shared_cache[k] = nil
        end
    end
end

local function copy_tags(src, dst)
    local out = dst or {}
    if type(src) == 'table' then
        for k, v in pairs(src) do
            if type(k) == 'string' and type(v) == 'boolean' then
                out[k] = v
            end
        end
    end
    return out
end

local function safe_in_state(game, ref, state_name)
    if type(game) ~= 'table' or ref == nil or type(game.Is_Object_In_State) ~= 'function' then
        return false
    end
    local ok, res = pcall(game.Is_Object_In_State, ref, state_name)
    return ok and res == true
end

local function safe_type_name(game, ref)
    if type(game) ~= 'table' or ref == nil or type(game.Get_Object_Type_Name) ~= 'function' then
        return nil
    end
    local ok, name = pcall(game.Get_Object_Type_Name, ref)
    return (ok and type(name) == 'string' and name ~= '') and name or nil
end

local function safe_object_id(game, ref)
    if type(game) ~= 'table' or ref == nil or type(game.Get_Object_ID) ~= 'function' then
        return nil
    end
    local ok, id = pcall(game.Get_Object_ID, ref)
    return (ok and id ~= nil) and id or nil
end

local function sanitize_scalar_fields(raw, clean)
    if raw.role ~= nil then
        if not VALID_ROLES[raw.role] then
            return false
        end
        clean.role = raw.role
    end
    if raw.class ~= nil then
        if not VALID_CLASSES[raw.class] then
            return false
        end
        clean.class = raw.class
    end
    if raw.wave_slot ~= nil then
        if not VALID_SLOTS[raw.wave_slot] then
            return false
        end
        clean.wave_slot = raw.wave_slot
    end
    return true
end

local function sanitize_numeric_fields(raw, clean)
    if raw.min_range ~= nil then
        if type(raw.min_range) ~= 'number' or raw.min_range < 0 or raw.min_range ~= raw.min_range then
            return false
        end
        clean.min_range = raw.min_range
    end
    if raw.speed ~= nil then
        if type(raw.speed) ~= 'number' or raw.speed <= 0 or raw.speed ~= raw.speed then
            return false
        end
        clean.speed = raw.speed
    end
    if raw.override_tracked ~= nil then
        clean.override_tracked = raw.override_tracked == true
    end
    if type(raw.tags) == 'table' then
        clean.tags = copy_tags(raw.tags)
    end
    return true
end

local function sanitize_spec(raw)
    if type(raw) ~= 'table' then
        return nil
    end
    local clean = {}
    if not sanitize_scalar_fields(raw, clean) or not sanitize_numeric_fields(raw, clean) then
        return nil
    end
    return clean
end

---Register or update custom unit trait rows for third-party mods (safe validation; malformed entries ignored).
---Modder example:
---  V2_RegisterUnitTraits({
---      COMPANY_MYMOD_HEAVY_MG = {
---          role = 'infantry',
---          class = 'fire_support',
---          wave_slot = 'overwatch',
---          speed = 165,
---          min_range = 2400,
---          tags = { overwatch = true, suppression = true },
---          override_tracked = true,
---      },
---  })
---@param entries table<string, table>
---@return integer added_count
function M.register_traits(entries)
    if type(entries) ~= 'table' then
        return 0
    end
    local added = 0
    for key, spec in pairs(entries) do
        if type(key) == 'string' and key ~= '' then
            local clean = sanitize_spec(spec)
            if clean ~= nil then
                custom_traits[string.upper(key)] = clean
                added = added + 1
            end
        end
    end
    if added > 0 then
        M.clear_cache()
    end
    return added
end

---Remove all runtime-registered custom trait rows and reserve counters (for tests and VM rollback).
function M.clear_registered_traits()
    custom_traits = {}
    reserve_counters = {}
    M.clear_cache()
end

---Register a mod startup hook `fn(UnitTraits, game, mod_company_data)` invoked after `LoadGameplayData`
---and on tactical mode activation before `sync_tracked_types(AIData)`.
---@param fn fun(traits: table, game: table, mod_company_data: table?)
---@return boolean
function M.register_startup_hook(fn)
    if type(fn) ~= 'function' then
        return false
    end
    for i = 1, #startup_hooks do
        if startup_hooks[i] == fn then
            return true
        end
    end
    startup_hooks[#startup_hooks + 1] = fn
    return true
end

---Run all registered mod startup hooks safely (`pcall`-isolated), executing each hook at most
---once per battle lifecycle (cleared on `clear_startup_hooks`) so repeated `LoadGameplayData`
---and `activate_mode` calls never double-register closures.
---@param game table
---@param mod_company_data table?
---@return integer ran
function M.run_startup_hooks(game, mod_company_data)
    local ran = 0
    for i = 1, #startup_hooks do
        local fn = startup_hooks[i]
        if not ran_startup_hooks[fn] then
            ran_startup_hooks[fn] = true
            if pcall(fn, M, game, mod_company_data) then
                ran = ran + 1
            end
        end
    end
    return ran
end

---Clear registered mod startup hooks and their execution markers (for tests and VM rollback).
function M.clear_startup_hooks()
    startup_hooks = {}
    ran_startup_hooks = {}
end

---Register an optional extra reserve counter callback `fn(game, data) -> integer` for third-party
---mods whose companies track reserves outside stock `InfantryCompanyCount`. Pass an optional
---string `key` to replace an existing counter idempotently across reloads or repeated hooks.
---@param fn fun(game: table, data: table?): number?
---@param key string?
---@return boolean
function M.register_reserve_counter(fn, key)
    if type(fn) ~= 'function' then
        return false
    end
    local clean_key = (type(key) == 'string' and key ~= '') and key or nil
    for i = 1, #reserve_counters do
        local row = reserve_counters[i]
        if (clean_key ~= nil and row.key == clean_key) or row.fn == fn then
            row.fn = fn
            if clean_key ~= nil then
                row.key = clean_key
            end
            return true
        end
    end
    reserve_counters[#reserve_counters + 1] = { key = clean_key, fn = fn }
    return true
end

---Sum non-negative extra reserve counts reported by registered mod counters (returns 0 in stock+V2).
---@param game table
---@param data table?
---@return integer
function M.count_extra_reserves(game, data)
    local total = 0
    for i = 1, #reserve_counters do
        local ok, n = pcall(reserve_counters[i].fn, game, data)
        if ok and type(n) == 'number' and n > 0 and n == n then
            total = total + math.floor(n)
        end
    end
    return total
end

---Mirror runtime-registered custom unit types into `AIData.ObjectsToTrack` when missing,
---so stock `DefenseManager.ObjectCreated` registers mod/OTT companies into `AIData.OwnedForces`.
---Case-insensitive against existing entries; never overwrites stock or mod entries.
---@param data table?
---@return integer added
function M.sync_tracked_types(data)
    if type(data) ~= 'table' or type(data.ObjectsToTrack) ~= 'table' then
        return 0
    end
    local existing = {}
    for k in pairs(data.ObjectsToTrack) do
        if type(k) == 'string' then
            existing[string.upper(k)] = true
        end
    end
    local added = 0
    for key, spec in pairs(custom_traits) do
        if not existing[key] then
            if spec.role == 'tank' then
                data.ObjectsToTrack[key] = 'TANK'
                existing[key] = true
                added = added + 1
            elseif spec.role == 'infantry' or spec.role == nil then
                data.ObjectsToTrack[key] = 'INFANTRY'
                existing[key] = true
                added = added + 1
            end
        end
    end
    return added
end

---Read feature toggle state from `unit_traitsData.features` (allows per-feature offline A/B overrides).
---@param feature_name string
---@param overrides table<string, boolean>?
---@return boolean
function M.feature_enabled(feature_name, overrides)
    if type(overrides) == 'table' and type(overrides[feature_name]) == 'boolean' then
        return overrides[feature_name]
    end
    local feats = type(active_cfg.features) == 'table' and active_cfg.features or nil
    return feats ~= nil and feats[feature_name] == true
end

local function match_pattern_role(cfg, upper_name)
    local patterns = type(cfg.role_patterns) == 'table' and cfg.role_patterns or {}
    for i = 1, #patterns do
        local spec = patterns[i]
        for j = 1, #spec.needles do
            if string.find(upper_name, spec.needles[j], 1, true) ~= nil then
                return spec.role, true
            end
        end
    end
    return nil, false
end

local function introspect_states(cfg, game, ref, tags)
    local state_roles = type(cfg.state_roles) == 'table' and cfg.state_roles or {}
    local state_role, state_slot
    for i = 1, #state_roles do
        local entry = state_roles[i]
        if safe_in_state(game, ref, entry.state) then
            state_role = entry.role
            state_slot = entry.wave_slot
            copy_tags(entry.tags, tags)
            break
        end
    end
    if safe_in_state(game, ref, 'WeatherEffectsImmune') then
        tags.weather_immune = true
    end
    if safe_in_state(game, ref, 'Australian') then
        tags.trench_arty_resist = true
    end
    if safe_in_state(game, ref, 'Canadian') then
        tags.smoke_screen = true
    end
    if safe_in_state(game, ref, 'Indian') then
        tags.morale_hold = true
    end
    return state_role, state_slot
end

local function apply_spec_overlay(profile, spec)
    if type(spec) ~= 'table' then
        return
    end
    if spec.role ~= nil then
        profile.role = spec.role
        profile.known = true
    end
    if spec.class ~= nil then
        profile.class = spec.class
    end
    if spec.wave_slot ~= nil then
        profile.wave_slot = spec.wave_slot
    end
    if spec.min_range ~= nil then
        profile.min_range = spec.min_range
    end
    if spec.speed ~= nil then
        profile.speed = spec.speed
    end
    if spec.override_tracked == true then
        profile.override_tracked = true
    end
    copy_tags(spec.tags, profile.tags)
end

local function default_class_for_role(role)
    if role == 'tank' then
        return 'tank'
    elseif role == 'artillery' then
        return 'artillery'
    elseif role == 'support' then
        return 'support'
    end
    return 'line'
end

local function enforce_non_infantry_slot_safety(profile)
    -- Hard guarantee: no tank, artillery gun, or aircraft ever receives an infantry assault slot.
    if profile.role ~= 'infantry' then
        if profile.wave_slot ~= 'overwatch' then
            profile.wave_slot = 'main'
        end
        profile.tags.storm = false
        profile.tags.wire_cutter = false
        profile.tags.sniper_capable = false
        profile.tags.sniper = false
    end
end

local function lookup_tracked_type(data, name, upper)
    if not name or type(data) ~= 'table' or type(data.ObjectsToTrack) ~= 'table' then
        return nil
    end
    return data.ObjectsToTrack[name] or (upper and data.ObjectsToTrack[upper]) or nil
end

local function resolve_base_role(cfg, game, data, ref, name, upper, tags)
    local state_role, state_slot = introspect_states(cfg, game, ref, tags)
    local tracked = lookup_tracked_type(data, name, upper)
    local tracked_roles = type(cfg.tracked_roles) == 'table' and cfg.tracked_roles or {}
    local tracked_role = tracked and tracked_roles[tracked] or nil
    local pat_role, pat_known = nil, false
    if upper ~= nil then
        pat_role, pat_known = match_pattern_role(cfg, upper)
    end
    local role = state_role or tracked_role or pat_role or 'infantry'
    local known = (state_role ~= nil) or (tracked_role ~= nil) or pat_known or (name == nil)
    return role, known, state_slot, tracked
end

local function apply_trait_layers(cfg, profile, upper, tracked)
    local stock_traits = type(cfg.stock_traits) == 'table' and cfg.stock_traits or nil
    if upper ~= nil and stock_traits ~= nil and stock_traits[upper] ~= nil then
        apply_spec_overlay(profile, stock_traits[upper])
    end
    local custom = upper ~= nil and custom_traits[upper] or nil
    local skip_tracked = profile.override_tracked or (custom ~= nil and custom.override_tracked == true)
    if tracked == 'INFANTRY_STORMTROOPER' and profile.role == 'infantry' and not skip_tracked then
        profile.class = 'assault'
        profile.wave_slot = 'lead_assault'
        profile.tags.storm = true
        profile.tags.morale_hold = true
    end
    if custom ~= nil then
        apply_spec_overlay(profile, custom)
    end
end

local function resolve_static_profile(cfg, game, data, ref)
    local name = safe_type_name(game, ref)
    local upper = name and string.upper(name) or nil
    local tags = {}
    local role, known, state_slot, tracked = resolve_base_role(cfg, game, data, ref, name, upper, tags)
    local profile = {
        name = name,
        upper = upper,
        role = role,
        known = known,
        class = default_class_for_role(role),
        wave_slot = state_slot or 'main',
        tags = tags,
        min_range = nil,
        speed = nil,
        override_tracked = false,
        tracked = tracked,
    }
    apply_trait_layers(cfg, profile, upper, tracked)
    enforce_non_infantry_slot_safety(profile)
    return profile
end

---Get or compute the cached static capability profile for a company (`O(1)` via explicit `cache`
---or the battle-scoped cache bound with `set_cache`).
---@param game table
---@param data table?
---@param ref any
---@param cache table?
---@param cfg table?
---@return table
function M.get_profile(game, data, ref, cache, cfg)
    local active_cache = type(cache) == 'table' and cache or shared_cache
    local id = safe_object_id(game, ref)
    local cur_name = safe_type_name(game, ref)
    if type(active_cache) == 'table' and id ~= nil and active_cache[id] ~= nil then
        local cached = active_cache[id]
        if cur_name ~= nil and cached.name == cur_name then
            return cached
        end
    end
    local profile = resolve_static_profile(cfg or active_cfg, game, data, ref)
    if type(active_cache) == 'table' and id ~= nil then
        active_cache[id] = profile
    end
    return profile
end

---Resolve a company's role (`'infantry'|'tank'|'artillery'|'support'`) and whether it was
---recognized via live engine states, tracked type, trait table, or name pattern.
---@param game table
---@param data table?
---@param ref any
---@param cache table?
---@param cfg table?
---@return 'infantry'|'tank'|'artillery'|'support', boolean
function M.classify_role(game, data, ref, cache, cfg)
    local profile = M.get_profile(game, data, ref, cache, cfg)
    return profile.role, profile.known
end

---Check whether sniper ability is live right now for an Elite company (reads `SniperAbilityActive`
---on the company or `AllowSniper` on the owning player — never hardcoded to a campaign turn).
---@param game table
---@param data table?
---@param ref any
---@param profile table?
---@return boolean
function M.is_sniper_active(game, data, ref, profile)
    local p = profile or M.get_profile(game, data, ref)
    if p.role ~= 'infantry' then
        return false
    end
    if safe_in_state(game, ref, 'SniperAbilityActive') then
        return true
    end
    if p.tags.sniper_capable == true and type(data) == 'table' and data.AIPlayer ~= nil then
        return safe_in_state(game, data.AIPlayer, 'AllowSniper')
    end
    return false
end

---Evaluate live firing range via `PGServer.Is_Target_Within_Company_Firing_Range(attacker, target)`.
---Preserves explicit `false` (even inside `fallback_range_sq`); falls back to `d2 <= fallback_range_sq`
---ONLY when the engine API is unavailable, errored, or returned `nil`. Never cached across ticks.
---@param server table?
---@param attacker_ref any
---@param target_ref any
---@param d2 number
---@param fallback_range_sq number
---@param use_live boolean?
---@return boolean
function M.is_target_in_firing_range(server, attacker_ref, target_ref, d2, fallback_range_sq, use_live)
    if
        use_live ~= false
        and type(server) == 'table'
        and type(server.Is_Target_Within_Company_Firing_Range) == 'function'
        and attacker_ref ~= nil
        and target_ref ~= nil
    then
        local ok, in_range = pcall(server.Is_Target_Within_Company_Firing_Range, attacker_ref, target_ref)
        if ok and type(in_range) == 'boolean' then
            return in_range
        end
    end
    return d2 <= fallback_range_sq
end

return M
