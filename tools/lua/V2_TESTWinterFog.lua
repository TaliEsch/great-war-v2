-- Only this TEST entry binds the selector. PG_Load resolves the named global in the
-- new strategic VM; neither the stock reference nor a hook table belongs in AI state.
local ok, loaded = pcall(require, 'AI.TGWStrategicAI')
if not ok or (loaded ~= nil and loaded ~= true) or type(TGWStrategicAI) ~= 'table' then
    return
end
local original = TGWStrategicAI.SelectWeatherType
if type(original) ~= 'function' or original == V2_TEST_SelectWinterWeather then
    return
end
local ok_data, data = pcall(require, 'V2.Mechanics.winter_fogData')
local ok_rule, rule = pcall(require, 'V2.Mechanics.winter_fog')
if
    not ok_data
    or not ok_rule
    or type(data) ~= 'table'
    or type(rule) ~= 'table'
    or type(rule.is_winter) ~= 'function'
    or type(rule.select_weather) ~= 'function'
    or type(math.random) ~= 'function'
then
    return
end
local stock_select = original

function V2_TEST_SelectWinterWeather(self, month)
    local weather = stock_select(self, month)
    if weather ~= data.blizzard or not rule.is_winter(month, data) then
        return weather
    end
    local rolled, roll = pcall(math.random)
    if not rolled then
        return weather
    end
    return rule.select_weather(weather, month, self.WEATHER_CHANCE_WINTER_FOG, roll, data)
end

TGWStrategicAI.SelectWeatherType = V2_TEST_SelectWinterWeather
