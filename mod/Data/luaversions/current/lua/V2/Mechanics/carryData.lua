---@class V2CarryRoute
---@field start string
---@field finish string
---@field region integer
---@field may integer
---@field june integer
---@field next string
---@field july integer
---@field east integer

-- Thionville entry and the guarded June return. P110 read these bounds; P107e/f proved 128 short rows.
---@class V2CarryData: V2RuleData
---@field instance string
---@field region integer
---@field depth integer
---@field age integer
---@field previous integer
---@field width integer
---@field height integer
---@field limit integer
---@field homeX integer
---@field homeY integer
---@field awayX integer
---@field awayY integer
---@field nextX integer
---@field nextY integer
---@field northX integer
---@field northY integer
---@field siteX integer
---@field siteY integer
---@field shift integer
---@field advance integer
---@field clearX integer
---@field clearY integer
---@field purchases {x:number, y:number, angle:number}[]
---@field controlHP number
---@field held boolean
---@field restart boolean
---@field connected boolean
---@field roster boolean
---@field frame? string
---@field datedOpening? boolean # Registered stock opening with multiple appearances.
---@field newBorders? boolean # A new approach can start at age zero.
---@field ordinary? boolean Player field, never the scripted checks.
---@field maximum? integer Native capture levels on that field.
---@field defender? string Original defender defining the strip axis.
---@field holder? string Surveyed defender when control has reversed. Not a saved placement key.
---@field recovery boolean
---@field ornes boolean
---@field chain {x:number[], y:number, south:number, north:number} Bezonvaux captured line
---@field remember? boolean Archive the paid June pair for one same-ground return.
---@field occupation? boolean Only the TEST German choice.
---@field turning? boolean Only the TEST July receiver.
---@field verdun boolean
---@field route V2CarryRoute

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
    -- P110 rounded command centres at initial deployment.
    homeX = 8180,
    homeY = -12380,
    awayX = -7660,
    awayY = 12420,
    -- First push only: the captured command becomes the receiving HQ.
    nextX = -7660,
    nextY = -8380,
    northX = 4820,
    northY = 10820,
    -- E72 measured the Basic behind X. Map 2 advances 13 full 1600-unit grid periods.
    siteX = 3380,
    siteY = 13220,
    shift = 20800,
    -- M1 Bezonvaux: 560 rows of 40, side margin 1,120, back strip 1,040.
    -- See docs/designs/map-layout.md. Inactive in the older projection controls.
    advance = 22400,
    -- Nominal May strip translated by the advance. Each work snaps independently.
    chain = { x = { 1460, 3380, 5300 }, y = -9180, south = 269.97802734375, north = 90.022003173828125 },
    clearX = 12540,
    clearY = -14480,
    -- Ornes: two paid French Basics, retained at full placement precision.
    purchases = {
        { x = -3819.96875, y = -9979.98828125, angle = 90.022003173828125 },
        { x = 980.02734375, y = -8380.0234375, angle = 90.022003173828125 },
    },
    -- Intact by default. Only the isolated damage and restart kits seal a different expected reading.
    controlHP = 800,
    -- Only the restart fixture defers the crossing until a saved campaign is loaded.
    restart = false,
    -- Stay on the same field. Never shift or place a trench on a hold.
    held = false,
    -- Only the three-work trial needs a reciprocal attachment record.
    connected = false,
    -- Only the full network trial includes communications and command joints.
    roster = false,
    -- Seal only for the June save and the recovery visit.
    recovery = false,
    ornes = false,
    verdun = false,
    route = {
        start = 'FAR_20X25_MAP_02_000_ALLIED_1916',
        finish = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916',
        region = 32,
        may = 17,
        june = 18,
        next = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916',
        july = 19,
        east = 6740,
    },
}
