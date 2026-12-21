-- The private 1916 kit replaces the two control IDs with the checked list of playable towns.
---@type V2RuleData
local data = {
    region_cause = 'construction',
    site = 'STRATEGIC_STRUCTURE_SUPPLY_DEPOT_01',
    effect = 'V2_Region_Effect_Depot_Constructing',
    order = {},
    regions = {},
}
for _, id in ipairs({ 8, 34 }) do
    local region = 'STRATEGIC_REGION_' .. id
    data.order[#data.order + 1] = region
    data.regions[region] = id
end
return data
