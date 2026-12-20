-- First Thionville engagement only. P110 read these bounds; P107e/f proved 128 short rows.
---@class V2CarryData: V2RuleData
---@field instance string
---@field region integer
---@field depth integer
---@field age integer
---@field previous integer
---@field width integer
---@field height integer
---@field limit integer
---@field siteX integer
---@field siteY integer
---@field shift integer
---@field controlHP number

---@type V2CarryData
return {
    instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
    region = 32,
    depth = 1,
    age = 17,
    previous = 0,
    width = 13660,
    height = 15520,
    limit = 128,
    -- E72 measured the Basic behind X. Map 2 advances 13 full 1600-unit grid periods.
    siteX = 3380,
    siteY = 13220,
    shift = 20800,
    -- Intact by default. Only the isolated damage kit seals a different expected reading.
    controlHP = 800,
}
