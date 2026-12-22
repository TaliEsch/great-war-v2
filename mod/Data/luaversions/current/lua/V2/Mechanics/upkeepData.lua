-- Synthetic control only. The archive inserts the checked May 1916 frontier.
---@type UpkeepData
local data = {
    price = 8,
    limits = { attack = 100, planned = 500, opportunity = 1000, normal = 1500, high = 3000, abundant = 10000 },
    towns = {},
    opening = '',
    neighbours = {},
    spacers = {},
}
-- Rows are region, starting side (0 for spacers), and adjacent playable towns.
for _, row in ipairs({ '1:1:2', '2:2:1', '3:0:' }) do
    local id, who, links = row:match('^(%d+):([012]):([%d,]*)$')
    local n = math.floor(assert(tonumber(id), 'missing town'))
    if who == '0' then
        data.spacers['SPACER_REGION_' .. n] = true
    else
        data.towns[#data.towns + 1] = n
        data.opening = data.opening .. who
        local peers = {}
        for peer in links:gmatch('%d+') do
            peers[#peers + 1] = math.floor(assert(tonumber(peer), 'missing neighbour'))
        end
        data.neighbours[n] = peers
    end
end
return data
