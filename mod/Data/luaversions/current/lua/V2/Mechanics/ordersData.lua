-- Hypothetical normalized inputs for an isolated replay, not discovered bindings.
---@class V2OrdersData
---@field enabled boolean
---@field prefix string
---@field defenders table<string,V2Defender>
---@field fields table<string,boolean>

---@type V2OrdersData
return {
    enabled = false,
    prefix = 'V2_orders_',
    defenders = {
        Faction2_Strategic = {
            source = 'STRATEGIC_REGION_19',
            dest = 'STRATEGIC_REGION_32',
            enemy = 'Faction1_Strategic',
        },
        Faction1_Strategic = {
            source = 'STRATEGIC_REGION_32',
            dest = 'STRATEGIC_REGION_19',
            enemy = 'Faction2_Strategic',
        },
    },
    fields = {
        FAR_20x25_MAP_02_000_ALLIED = true,
        FAR_20x25_MAP_02_000_ALLIED_1916 = true,
        FAR_20x25_MAP_02_000_ALLIED_1918 = true,
    },
}
