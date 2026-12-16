-- Ordered source/destination pairs, not a list of independently swappable region IDs.
local data = {
    region_cause = 'destroyed',
    effect = 'V2_front_memory_BrokenApproaches',
    receipt = true,
    order = {},
    regions = {},
    edges = {},
    thresholds = {},
}
for _, id in ipairs({ 19, 20, 32 }) do
    local region = 'STRATEGIC_REGION_' .. id
    data.order[#data.order + 1] = region
    data.regions[region] = id
end
for i = 2, 3 do
    local a, b = data.order[1], data.order[i]
    data.edges[a .. ':' .. b], data.edges[b .. ':' .. a] = true, true
end
for base, limit in pairs({
    FIRING_TRENCH_BASIC = 2,
    FIRING_TRENCH_ADVANCED = 2,
    COMMUNICATION_TRENCH_TRIANGLE_TEST = 2,
    TRENCH_RESERVE_BUNKER = 1,
}) do
    data.thresholds[base] = limit
    for i = 1, 5 do
        data.thresholds[base .. '_0' .. i] = limit
    end
end
return data
