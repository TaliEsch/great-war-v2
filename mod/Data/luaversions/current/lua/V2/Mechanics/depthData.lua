-- Build 17044257, Strategic_Regions.xml:1526,2802; Regions_1916.xml:213,422.
-- Ground keys, not dated leaves. No substitute for the unauthored third and fourth maps.
---@class V2DepthData: V2RuleData
---@field source string
---@field dest string
---@field attacker string
---@field defender string
---@field origin integer
---@field originMaximum integer
---@field levels integer
---@field loss string
---@field victory string
---@field ground string[]

---@type V2DepthData
return {
    source = 'STRATEGIC_REGION_19',
    dest = 'STRATEGIC_REGION_32',
    attacker = 'Faction1_Strategic',
    defender = 'Faction2_Strategic',
    origin = 3,
    originMaximum = 4,
    levels = 4,
    -- Two manual controls only (E11, E27). Names from GameConstants.xml:502–510, not score cutoffs.
    loss = 'TacticalMinorLoss',
    victory = 'TacticalGreatVictory',
    ground = { 'FAR_20X25_MAP_02', 'V2_THIONVILLE_EXT_SLICE2' },
}
