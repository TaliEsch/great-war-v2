---@class V2ReliefData: V2RuleData
---@field instance string
---@field defender integer
---@field age integer
---@field battles integer
---@field trench string
---@field seconds integer
---@field checks integer
---@field unfit string[]

---@type V2ReliefData
return {
    instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
    defender = 32,
    age = 17,
    battles = 0,
    trench = 'PLAYER_COMMAND_TRENCH',
    seconds = 90,
    checks = 5,
    unfit = { 'Dead', 'InfantryBreaking', 'IsSurrendering', 'IsWithdrawing' },
}
