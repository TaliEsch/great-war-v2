-- Stock counts the offer turn. The exchange closes before turn 48's purchases.
-- Only the untouched pool entry is eligible; never rewrite a mission in progress.
---@param shared table? Stock secondary mission templates before the first offer.
---@param endless boolean? Unknown and endless campaigns keep the original window.
local function beforeLock(shared, endless)
    local row = shared and shared.EVENT_OBJ_304
    if
        endless == false
        and row
        and row.eventType == 'SecondaryMission'
        and row.previousResearch == 'TECH_NODE_LUXURY_PROPAGANDA_1'
        and row.startTurn == 15
        and row.endTurn == 48
        and row.delay == 1
        and row.active == false
    then
        row.endTurn = 43
    end
end
return beforeLock
