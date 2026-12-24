---@alias V2CraterMesh 'pr_ob_craterMesh_02'|'pr_ob_craterMesh_04'|'pr_ob_craterMesh_06'
---@class V2CraterHole
---@field mesh V2CraterMesh
---@field x integer
---@field y integer
---@field angle integer

---@class V2CraterData: V2RuleData
---@field offsets table<string,integer>
---@field fronts table<integer,boolean>
---@field patches integer[][]
---@field scatter V2CraterHole[]
---@field margin integer
---@field radius integer
---@field clearance integer
---@field tolerance number
---@field limit integer

---@type V2CraterData
return {
    -- Same ground on both approaches. Ornes starts 560 rows north of Bezonvaux.
    offsets = { V2_THIONVILLE_EXT_SLICE2_ALLIED_1916 = 0, V2_THIONVILLE_EXT_SLICE3_ALLIED_1916 = 22400 },
    fronts = { [19] = true, [32] = true },
    margin = 14480, -- keep a whole scatter inside the playable ends, not the cropped fringe
    radius = 2500, -- a miss within about one firing trench length, not across the battlefield
    clearance = 1350, -- allow for a 960-unit trench half-length plus the scatter's reach
    tolerance = 0.04, -- small native position and heading quantization, not relocation
    limit = 999, -- three-digit front counters only; reject uninitialized or corrupt headers
    -- Open verges in Bezonvaux coordinates. Middle two clear on both leaves.
    -- Reflect the pattern by site, never by visit or side.
    patches = {
        { -3480, 2160, 1, -1 },
        { 840, 4080, -1, 1 },
        { -3240, 10440, 1, 1 },
        { 2400, 12120, -1, -1 },
        { -9600, 17480, 1, -1 },
        { -5640, 26960, -1, 1 },
    },
    scatter = {
        { mesh = 'pr_ob_craterMesh_04', x = -249, y = -138, angle = 31 },
        { mesh = 'pr_ob_craterMesh_06', x = 26, y = 93, angle = 158 },
        { mesh = 'pr_ob_craterMesh_02', x = 301, y = 12, angle = 274 },
    },
}
