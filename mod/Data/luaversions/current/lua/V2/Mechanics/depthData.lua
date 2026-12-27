-- Build 17044257, Strategic_Regions.xml:1526,2802; Regions_1916.xml:213,422.
---@class V2DepthSite
---@field instance string
---@field homeX integer
---@field homeY integer
---@field awayX integer
---@field awayY integer
---@field title? string # Custom deployment heading. Stock supplies its own.
---@field relief? table<string,integer[][]> # Ordered Basic centres by army.
---@field parent? string # Fixed approach; exact stock lookup for the dated control orientation.
---@field stock? boolean
---@field late? string
---@field early? string # First appearance on a fixed family, bare name or regional alias. Omitted in the native-only pilot.

---@class V2DepthRoute
---@field frame? string # Registered play bounds and no-build strips.
---@field source integer
---@field attacker string
---@field defender string
---@field originMaximum integer
---@field maximum integer
---@field year integer
---@field sites table<integer,string>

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
---@field fixedBanks? boolean # Use each army’s surveyed HQ, not the incoming border marker.
---@field newBorders? boolean # A new approach can start at any depth.
---@field routes table<integer,V2DepthRoute>
---@field sites table<string,V2DepthSite>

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
    -- Played 1916 campaign (P109, P132, P135, P218a). The suffix names the art, not the attacker.
    -- The French command stays south on both approaches. Only the player atlas fixes Map 02 on every border.
    sites = {
        opening = {
            instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
            homeX = 8180,
            homeY = -12380,
            awayX = -7660,
            awayY = 12420,
            stock = true,
            late = 'FAR_20X25_MAP_02_000_ALLIED_1918',
        },
        bezonvaux = {
            title = 'Bezonvaux',
            instance = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916',
            homeX = -7660,
            homeY = -9980,
            awayX = 4820,
            awayY = 12420,
        },
        ornes = {
            title = 'Ornes',
            instance = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916',
            homeX = 4820,
            homeY = -9980,
            awayX = 6740,
            awayY = 12420,
        },
    },
    -- Native destination → one-based depth. Holes are intentional; never reverse a route by arithmetic.
    routes = {
        [32] = {
            source = 19,
            attacker = 'Faction1_Strategic',
            defender = 'Faction2_Strategic',
            originMaximum = 4,
            maximum = 4,
            year = 1916,
            sites = { 'opening', 'bezonvaux', 'ornes' },
        },
        [19] = {
            source = 32,
            attacker = 'Faction2_Strategic',
            defender = 'Faction1_Strategic',
            originMaximum = 4,
            maximum = 4,
            year = 1916,
            sites = { [2] = 'ornes', [3] = 'bezonvaux' },
        },
    },
}
