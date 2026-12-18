-- Pilot distances are world units; the race is a conservative estimate, not pathfinding.
---@class V2BlockData: V2RuleData
---@field instance string
---@field defender integer
---@field age integer
---@field battles integer
---@field headquarters string
---@field cover integer
---@field fit number
---@field approach integer
---@field progress integer
---@field depth integer
---@field width integer
---@field run integer
---@field column integer
---@field detour number
---@field entry integer

---@type V2BlockData
return {
    -- Fresh May 1916 attack on Thionville; count posts within one claim radius.
    instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
    defender = 32,
    age = 17,
    battles = 0,
    headquarters = 'GERMAN_COMMAND_TRNCH',
    cover = 2200,
    -- Keep weakened reserves out of the diversion. Check both health and morale.
    fit = 0.75,
    approach = 7000,
    progress = 100,
    depth = 6000,
    width = 2200,
    -- Formation_Agent_Objects base 165; Company_Effect_Generators adds 40 in column.
    run = 165,
    column = 205,
    detour = 1.25,
    entry = 5,
}
