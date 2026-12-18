-- Pilot distances are world units; the race is a conservative estimate, not pathfinding.
---@class V2BlockData: V2RuleData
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
    approach = 7000,
    progress = 100,
    depth = 6000,
    width = 2200,
    run = 165,
    column = 205,
    detour = 1.25,
    entry = 5,
}
