-- Over the Top (Workshop 2993435986) compatibility helpers for branch w/ott-compat.
-- Pure policy module: zero globals, zero OTT data copied. Reads the player's installed
-- AI.ModCompanyData at runtime via normal pcall(require) supplied by the caller.
local M = {}

-- Owner ruling (26 Dec): keep Over the Top's 42 AI pop / 32 human pop / 40 MaxPopulationCap untouched.
M.EXPECTED_AI_POP = 42
M.OTT_HUMAN_POP = 32

local function has_company_entries(tbl)
    if type(tbl) ~= 'table' then
        return false
    end
    for _, item in pairs(tbl) do
        if type(item) == 'table' and type(item.CompanyName) == 'string' and item.CompanyName ~= '' then
            return true
        end
    end
    return false
end

---Resolve ModCompanyData from stock path or OTT's installed AI.ModCompanyData path.
---Returns `(data, source)` where `source` is `'stock_path'`, `'ott_fallback'`, or `'missing'`.
---@param current any
---@param fallback_loader (fun(): boolean, any)?
---@return any, 'stock_path'|'ott_fallback'|'missing'
function M.load_mod_companies(current, fallback_loader)
    if has_company_entries(current) then
        return current, 'stock_path'
    end
    if type(fallback_loader) == 'function' then
        local ok, loaded = fallback_loader()
        if ok and has_company_entries(loaded) then
            return loaded, 'ott_fallback'
        end
    end
    return current, 'missing'
end

---Fallback role classification for OTT company names not yet matched by stock patterns.
---@param upper_name string?
---@return 'infantry'?, boolean
function M.classify_fallback(upper_name)
    if type(upper_name) == 'string' and string.find(upper_name, 'WEAPONS', 1, true) ~= nil then
        return 'infantry', true
    end
    return nil, false
end

local function is_weapons_infantry_attr(obj_type, attr, tracked)
    if type(obj_type) ~= 'string' or type(attr) ~= 'string' or attr == 'InfantryCompanyCount' then
        return false
    end
    if string.find(string.upper(obj_type), 'WEAPONS', 1, true) == nil then
        return false
    end
    local kind = tracked and tracked[obj_type] or nil
    return kind == nil or kind == 'INFANTRY' or kind == 'INFANTRY_STORMTROOPER'
end

local function read_positive_attr(game, player, attr)
    local ok, val = pcall(game.Get_Object_Attribute_Value, player, attr)
    return (ok and type(val) == 'number' and val > 0) and math.floor(val) or 0
end

---Sum registered OTT weapons-company reserve attributes (safe fallback for read_reserves).
---@param game table?
---@param data table?
---@return integer
function M.count_extra_infantry_reserves(game, data)
    local can_read = type(game) == 'table' and type(game.Get_Object_Attribute_Value) == 'function'
    if
        not can_read
        or type(data) ~= 'table'
        or data.AIPlayer == nil
        or type(data.PlayerAttributes) ~= 'table'
    then
        return 0
    end
    local tracked = type(data.ObjectsToTrack) == 'table' and data.ObjectsToTrack or nil
    local total = 0
    for obj_type, attr in pairs(data.PlayerAttributes) do
        if is_weapons_infantry_attr(obj_type, attr, tracked) then
            total = total + read_positive_attr(game, data.AIPlayer, attr)
        end
    end
    return total
end

local function read_pop_attr(game, player, attr)
    if type(game) ~= 'table' or player == nil or type(game.Get_Object_Attribute_Value) ~= 'function' then
        return nil
    end
    local ok, val = pcall(game.Get_Object_Attribute_Value, player, attr)
    if ok and type(val) == 'number' then
        return math.floor(val)
    end
    return nil
end

---Verify OTT presence and Mod Manager load order at AI startup.
---Returns `(ok, message)` suitable for concise logging without personal data.
---@param mode string
---@param game table?
---@param ai_player any
---@param human_player any
---@param mod_source string?
---@param expected_ai_pop integer?
---@return boolean, string
function M.check_startup(mode, game, ai_player, human_player, mod_source, expected_ai_pop)
    local tag = type(mode) == 'string' and mode or 'ai'
    local src = type(mod_source) == 'string' and mod_source or 'unknown'
    local human_pop = read_pop_attr(game, human_player or ai_player, 'StartingHumanPopulation')
    local ai_pop = read_pop_attr(game, ai_player, 'StartingAIPopulation')
    local ott_present = (src == 'stock_path' or src == 'ott_fallback')
        or (human_pop == M.OTT_HUMAN_POP)
        or (ai_pop == M.EXPECTED_AI_POP)
    if not ott_present then
        return false,
            'V2-OTT warning ['
                .. tag
                .. ']: Over the Top (2993435986) not detected (ott='
                .. src
                .. ' human_pop='
                .. tostring(human_pop)
                .. ' ai_pop='
                .. tostring(ai_pop)
                .. ')'
    end
    if expected_ai_pop ~= nil and ai_pop ~= nil and ai_pop ~= expected_ai_pop then
        return false,
            'V2-OTT warning ['
                .. tag
                .. ']: unexpected OTT ai_pop (ai_pop='
                .. tostring(ai_pop)
                .. ' expected='
                .. tostring(expected_ai_pop)
                .. ')'
    end
    return true,
        'V2-OTT ok ['
            .. tag
            .. ']: ott='
            .. src
            .. ' human_pop='
            .. tostring(human_pop)
            .. ' ai_pop='
            .. tostring(ai_pop)
end

---Convenience wrapper extracting `AIPlayer`/`HumanPlayer` from `AIData` or `TGWStrategicAI`.
---@param mode string
---@param game table?
---@param data table?
---@param mod_source string?
---@param expected_ai_pop integer?
---@return boolean, string
function M.check_startup_data(mode, game, data, mod_source, expected_ai_pop)
    local ai_p = type(data) == 'table' and data.AIPlayer or nil
    local hu_p = type(data) == 'table' and data.HumanPlayer or nil
    return M.check_startup(mode, game, ai_p, hu_p, mod_source, expected_ai_pop)
end

return M
