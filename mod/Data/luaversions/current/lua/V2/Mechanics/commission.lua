-- Stock owns payment and the upgrade click. Only the construction lock lives in V2.
local rule = { id = 'commission', version = 1, events = { strategic_built = true, ownership = true } }

---@param state V2RuleState
---@return boolean
function rule.valid(state)
    return type(state) == 'table' and next(state) == nil
end

---@param state V2RuleState
---@param event V2Event
---@param data V2RuleData
---@return V2RuleState, V2RegionIntent[]
function rule.step(state, event, data)
    local region = event.region
    if
        event.kind ~= 'strategic_built'
        or not region
        or not data.regions[region]
        or event.count ~= 1
        or event.object_type ~= data.site
    then
        return state, {}
    end
    return state,
        {
            {
                kind = 'region',
                id = 'V2_commission_' .. region .. '_' .. event.round,
                region = region,
                source = region,
                cause = 'construction',
                expires = event.round + 2,
            },
        }
end
return rule
