-- Positive-only runtime Over the Top detection, optional trait registration, and extra
-- infantry reserve summing for Great War V2.
-- Pure zero-top-level-require policy module: zero globals, zero OTT files/text copied,
-- zero dependency on Over the Top. When Over the Top is absent, `is_ott_active()` returns
-- `false` and zero OTT trait rows or reserve counters are registered.

local M = {}

local DEFAULT_CFG = {
    detect_probe = {
        object_type = 'COMPANY_Weapons_German',
        attribute = 'TACTICALPRICE',
    },
    company_keys = {
        COMPANY_WEAPONS_GERMAN = true,
        COMPANY_WEAPONS_BRITISH = true,
        COMPANY_WEAPONS_FRENCH = true,
        COMPANY_WEAPONS_AMERICAN = true,
    },
    ott_traits = {},
}

local active_cfg = DEFAULT_CFG

---Bind `ott_unit_traitsData` config (called once at AI startup or in tests).
---@param cfg table?
function M.set_config(cfg)
    active_cfg = type(cfg) == 'table' and cfg or DEFAULT_CFG
end

local function is_positive_finite(val)
    return type(val) == 'number' and val == val and val > 0
end

local function probe_default_price(game, probe)
    if
        type(game) ~= 'table'
        or type(game.Get_Default_Attribute_Value) ~= 'function'
        or type(probe) ~= 'table'
        or type(probe.object_type) ~= 'string'
        or type(probe.attribute) ~= 'string'
    then
        return false
    end
    local ok, val = pcall(game.Get_Default_Attribute_Value, probe.object_type, probe.attribute, 0)
    return ok and is_positive_finite(val)
end

local function has_ott_mod_company(mod_company_data, company_keys)
    if type(mod_company_data) ~= 'table' or type(company_keys) ~= 'table' then
        return false
    end
    for _, item in pairs(mod_company_data) do
        if type(item) == 'table' and type(item.CompanyName) == 'string' and item.CompanyName ~= '' then
            if company_keys[string.upper(item.CompanyName)] == true then
                return true
            end
        end
    end
    return false
end

---Detect whether Over the Top is active at runtime using strictly positive checks only.
---Returns `false` on `0`, `nil`, negative, `NaN`, errors, unrelated pop-cap changes, or
---unknown third-party companies in `ModCompanyData`.
---@param game table?
---@param mod_company_data table?
---@param cfg table?
---@return boolean
function M.is_ott_active(game, mod_company_data, cfg)
    local c = type(cfg) == 'table' and cfg or active_cfg
    if probe_default_price(game, c.detect_probe) then
        return true
    end
    return has_ott_mod_company(mod_company_data, c.company_keys)
end

local function build_tracked_upper(tracked)
    if type(tracked) ~= 'table' then
        return nil
    end
    local out = {}
    for k, v in pairs(tracked) do
        if type(k) == 'string' then
            out[string.upper(k)] = v
        end
    end
    return out
end

local function is_extra_infantry_attr(obj_type, attr, tracked_upper)
    if type(obj_type) ~= 'string' or type(attr) ~= 'string' or attr == '' then
        return false
    end
    if string.upper(attr) == 'INFANTRYCOMPANYCOUNT' then
        return false
    end
    local kind = tracked_upper and tracked_upper[string.upper(obj_type)] or nil
    return kind == nil or kind == 'INFANTRY' or kind == 'INFANTRY_STORMTROOPER'
end

local function read_positive_int(game, player, attr)
    local ok, val = pcall(game.Get_Object_Attribute_Value, player, attr)
    if ok and is_positive_finite(val) then
        return math.floor(val)
    end
    return 0
end

---Sum positive extra infantry company reserve attributes registered in `data.PlayerAttributes`
---(e.g. OTT Weapons Companies or third-party infantry mods). Returns `0` in stock+V2 where
---only `InfantryCompanyCount` is present. Case-insensitive on `ObjectsToTrack` and deduplicates
---attribute names so aliased entries never double-count.
---@param game table?
---@param data table?
---@return integer
function M.count_extra_infantry_reserves(game, data)
    if
        type(game) ~= 'table'
        or type(game.Get_Object_Attribute_Value) ~= 'function'
        or type(data) ~= 'table'
        or data.AIPlayer == nil
        or type(data.PlayerAttributes) ~= 'table'
    then
        return 0
    end
    local tracked_upper = build_tracked_upper(data.ObjectsToTrack)
    local seen_attrs = {}
    local total = 0
    for obj_type, attr in pairs(data.PlayerAttributes) do
        if is_extra_infantry_attr(obj_type, attr, tracked_upper) then
            local attr_key = string.upper(attr)
            if not seen_attrs[attr_key] then
                seen_attrs[attr_key] = true
                total = total + read_positive_int(game, data.AIPlayer, attr)
            end
        end
    end
    return total
end

---Register Over the Top non-introspectable unit traits and extra infantry reserve counter into
---`V2_AI_UnitTraits` ONLY when Over the Top is positively detected at runtime. No-op when OTT
---is absent. Safe and idempotent across repeated startup hook invocations (`LoadGameplayData`
---and `activate_mode`) because `M.count_extra_infantry_reserves` is registered by stable function
---identity.
---@param traits_mod table?
---@param game table?
---@param mod_company_data table?
---@param cfg table?
---@return boolean active, integer registered_count
function M.register_if_active(traits_mod, game, mod_company_data, cfg)
    local c = type(cfg) == 'table' and cfg or active_cfg
    if not M.is_ott_active(game, mod_company_data, c) then
        return false, 0
    end
    if type(traits_mod) ~= 'table' or type(traits_mod.register_traits) ~= 'function' then
        return true, 0
    end
    local rows = type(c.ott_traits) == 'table' and c.ott_traits or {}
    local added = traits_mod.register_traits(rows)
    if type(traits_mod.register_reserve_counter) == 'function' then
        traits_mod.register_reserve_counter(M.count_extra_infantry_reserves)
    end
    return true, type(added) == 'number' and math.floor(added) or 0
end

return M
