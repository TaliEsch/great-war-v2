-- Only the fixed four-star approaches enter here. March imports the stock
-- map once. Leave its draw, fort setup and objective wording in stock hands.
local orders = require('MapScripts.V2_MarchOrders')
local parents = {}
for _, site in pairs(require('V2.Mechanics.depthData').sites) do
    if site.parent then
        local family = assert(site.parent:match('^(.+)_1916$'))
        parents[site.early] = family
        parents[site.instance] = site.parent
        parents[site.late] = family .. '_1918'
    end
end

local function translate(lookup)
    return function(name)
        local parent = type(name) == 'string' and parents[name:upper()]
        return lookup(parent or name)
    end
end

-- Rebind the script's global, never edit the shared PG import.
InstanceInfo = {
    GetBaseInstance = translate(InstanceInfo.GetBaseInstance),
    GetTxtTagInstance = translate(InstanceInfo.GetTxtTagInstance),
}
return orders
