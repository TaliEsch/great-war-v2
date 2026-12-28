-- Pure selector. The TEST entry supplies stock weather and rolls.
local DEFAULT_DATA = {
    winter_months = {
        [12] = true,
        [1] = true,
        [2] = true,
    },
    default_fog_chance = 0.25,
    blizzard = 'STRATEGIC_REGION_EFFECT_BLIZZARD',
    heavy_fog = 'STRATEGIC_REGION_EFFECT_HEAVY_FOG',
}

local M = {}

local function pick_data(data)
    return type(data) == 'table' and data or DEFAULT_DATA
end

local function is_finite_unit(value)
    return type(value) == 'number' and value == value and value >= 0 and value <= 1
end

---Return true when the campaign month is in winter (Dec, Jan, or Feb).
---@param month any
---@param data? table
---@return boolean
function M.is_winter(month, data)
    local cfg = pick_data(data)
    local months = type(cfg.winter_months) == 'table' and cfg.winter_months or DEFAULT_DATA.winter_months
    return type(month) == 'number' and months[month] == true
end

---Resolve a bounded [0, 1] winter fog probability, falling back to stock's 0.25 default.
---@param value any
---@param data? table
---@return number
function M.resolve_chance(value, data)
    if is_finite_unit(value) then
        return value
    end
    local cfg = pick_data(data)
    if is_finite_unit(cfg.default_fog_chance) then
        return cfg.default_fog_chance
    end
    return DEFAULT_DATA.default_fog_chance
end

---Convert a stock winter Blizzard draw into Heavy Fog when roll < fog_chance.
---Never changes non-winter months, never produces Heavy Storms, and fails closed on bad rolls.
---@param stock_weather any
---@param month any
---@param fog_chance any
---@param roll any
---@param data? table
---@return any
function M.select_weather(stock_weather, month, fog_chance, roll, data)
    local cfg = pick_data(data)
    local blizzard = type(cfg.blizzard) == 'string' and cfg.blizzard or DEFAULT_DATA.blizzard
    local heavy_fog = type(cfg.heavy_fog) == 'string' and cfg.heavy_fog or DEFAULT_DATA.heavy_fog
    if not M.is_winter(month, cfg) or stock_weather ~= blizzard then
        return stock_weather
    end
    if type(roll) ~= 'number' or roll ~= roll or roll < 0 or roll >= 1 then
        return stock_weather
    end
    if roll < M.resolve_chance(fog_chance, cfg) then
        return heavy_fog
    end
    return stock_weather
end

return M
