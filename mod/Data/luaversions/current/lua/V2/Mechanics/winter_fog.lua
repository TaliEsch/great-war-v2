-- Pure deterministic winter weather selector and safe additive hook for TGWStrategicAI.
-- Leaves non-winter months (Mar-Nov), tutorial suppression, next-turn removal, and winter storm
-- exclusion untouched; takes explicit data and rng inputs so the module stays pure and fails closed.
local DEFAULT_DATA = {
    winter_months = {
        [12] = true,
        [1] = true,
        [2] = true,
    },
    default_fog_chance = 0.25,
    blizzard = 'STRATEGIC_REGION_EFFECT_BLIZZARD',
    heavy_fog = 'STRATEGIC_REGION_EFFECT_HEAVY_FOG',
    heavy_storms = 'STRATEGIC_REGION_EFFECT_HEAVY_STORMS',
    allow_winter_storm = false,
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

---Wrap ai_table.SelectWeatherType idempotently to enable winter fog draws without forking stock.
---@param ai_table table
---@param opts { rng: (fun(): number), data?: table, fog_chance?: number }
---@return boolean, (fun(): nil) | nil
function M.install(ai_table, opts)
    if type(ai_table) ~= 'table' or type(ai_table.SelectWeatherType) ~= 'function' then
        return false, nil
    end
    local existing = ai_table._v2_winter_fog
    if type(existing) == 'table' and type(existing.uninstall) == 'function' then
        return true, existing.uninstall
    end
    if type(opts) ~= 'table' or type(opts.rng) ~= 'function' then
        return false, nil
    end
    local orig = ai_table.SelectWeatherType
    local rng = opts.rng
    local cfg = pick_data(opts.data)
    local blizzard = type(cfg.blizzard) == 'string' and cfg.blizzard or DEFAULT_DATA.blizzard
    local override_chance = opts.fog_chance

    local function wrapped(self, month)
        local stock_weather = orig(self, month)
        if not M.is_winter(month, cfg) or stock_weather ~= blizzard then
            return stock_weather
        end
        local chance = override_chance
        if chance == nil and type(self) == 'table' then
            chance = self.WEATHER_CHANCE_WINTER_FOG
        end
        local ok_roll, roll = pcall(rng)
        if not ok_roll then
            return stock_weather
        end
        return M.select_weather(stock_weather, month, chance, roll, cfg)
    end

    local function uninstall()
        if ai_table.SelectWeatherType == wrapped then
            ai_table.SelectWeatherType = orig
        end
        if ai_table._v2_winter_fog and ai_table._v2_winter_fog.wrapped == wrapped then
            ai_table._v2_winter_fog = nil
        end
    end

    ai_table._v2_winter_fog = {
        orig = orig,
        wrapped = wrapped,
        uninstall = uninstall,
    }
    ai_table.SelectWeatherType = wrapped
    return true, uninstall
end

return M
