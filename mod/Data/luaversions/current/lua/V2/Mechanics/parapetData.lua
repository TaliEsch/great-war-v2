-- Deployment at X only. The controller's reserve is separate from spendable Supply.
---@class ParapetData: V2RuleData
---@field card string
---@field price integer
---@field turn string
---@field leave string
---@field confirmTurn string
---@field confirmLeave string
---@field north number
---@field south? number # Player orders only.

---@type ParapetData
return {
    card = 'V2_TURN_AT_X',
    price = 1,
    turn = 'V2_X_TURN',
    leave = 'V2_X_KEEP',
    confirmTurn = 'V2_X_TURN_CONFIRM',
    confirmLeave = 'V2_X_KEEP_CONFIRM',
    -- The opposite stock Basic (03) is not exactly 90 degrees in the game grid.
    north = 90.022003173828125,
}
