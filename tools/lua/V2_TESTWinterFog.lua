-- Isolated TEST strategic AI entrypoint wrapping unmodified stock AI.TGWStrategicAI.
-- Activates winter fog draws (Dec-Feb) via V2.Mechanics.winter_fog while leaving tactical AI,
-- non-winter months, tutorial weather suppression, and winter storm exclusion stock.
local ok_stock, stock_res = pcall(function()
    return require('AI.TGWStrategicAI')
end)
if ok_stock and (stock_res == nil or stock_res == true) and type(TGWStrategicAI) == 'table' then
    local ok_data, winter_fog_data = pcall(function()
        return require('V2.Mechanics.winter_fogData')
    end)
    local ok_mod, winter_fog = pcall(function()
        return require('V2.Mechanics.winter_fog')
    end)
    if
        ok_data
        and ok_mod
        and type(winter_fog_data) == 'table'
        and type(winter_fog) == 'table'
        and type(winter_fog.install) == 'function'
    then
        pcall(winter_fog.install, TGWStrategicAI, {
            data = winter_fog_data,
            rng = math.random,
        })
    end
end
