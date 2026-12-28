-- Static constants and owner-ruled budgets for Battle Scars (pure data, zero engine calls).
-- Owner rulings (27-28 Dec 2026): realistic-only tone (no none/few/realistic toggle),
-- cover/movement/sight never change, stock ground materials first by name, graves only
-- behind own lines or on former no man's land after the front moves past, light 1916/1918
-- starting seeds only (no pre-shelled map versions), render bounds match carry.lua:452-454.
---@class ScarFrameSpec
---@field width integer
---@field height integer
---@field clearX integer
---@field clearY integer
---@field advance integer

---@class ScarBudgetProfile
---@field max_patches integer
---@field max_craters integer
---@field max_active_decals integer
---@field max_remains integer
---@field max_graves integer
---@field max_debris integer
---@field max_wrecks integer

---@class ScarSeedCell
---@field c integer
---@field r integer
---@field shell integer
---@field wood integer
---@field dead integer

---@class ScarsData: V2RuleData
---@field version integer
---@field cell_size integer
---@field kv_prefix string
---@field max_fields integer
---@field max_cells_per_field integer
---@field max_packet_bytes integer
---@field max_shell integer
---@field max_wood integer
---@field max_dead integer
---@field max_quiet integer
---@field frames table<string, ScarFrameSpec>
---@field budgets table<string, ScarBudgetProfile>
---@field materials table<string, string>
---@field historical_seeds table<integer, table<integer, ScarSeedCell[]>>

---@type ScarsData
return {
    version = 1,
    -- Exact integer divisor of both Deep Front advances: 22400/1600 = 14 rows, 19200/1600 = 12 rows.
    cell_size = 1600,
    kv_prefix = 'df.sc',
    max_fields = 128,
    max_cells_per_field = 400,
    max_packet_bytes = 8192,
    max_shell = 7,
    max_wood = 3,
    max_dead = 3,
    max_quiet = 15,
    -- Playable half-extents and inner render clear bounds matching carry.lua:452-454.
    frames = {
        wide = { width = 13660, height = 15520, clearX = 12540, clearY = -14480, advance = 22400 },
        standard = { width = 12440, height = 15520, clearX = 11080, clearY = -14480, advance = 22400 },
        compact = { width = 12620, height = 13860, clearX = 11580, clearY = -12820, advance = 19200 },
    },
    -- Performance presets only (no none/few/realistic dead toggle per owner 27 Dec 12:55).
    budgets = {
        normal = {
            max_patches = 160,
            max_craters = 140,
            max_active_decals = 450,
            max_remains = 50,
            max_graves = 24,
            max_debris = 60,
            max_wrecks = 6,
        },
        weak = {
            max_patches = 80,
            max_craters = 60,
            max_active_decals = 250,
            max_remains = 24,
            max_graves = 12,
            max_debris = 30,
            max_wrecks = 3,
        },
    },
    -- Stock ShadowBlobMaterials.xml ground materials first by name (owner 27 Dec 13:01).
    materials = {
        belt = 'Shadowblob_Strategic_Map_Frontline_Craters',
        crater = 'Shadowblob_Bump_Crater_01',
        mud = 'Shadowblob_Bump_Crater_Mud_00',
        scorch = 'Shadowblob_Generic_Scortch_Mark',
        aged = 'Shadowblob_Bump_Test',
    },
    -- Light starting damage on historically contested Depth-1 late-start fronts only.
    -- Quiet/rear depths remain clean until fought over; never overwrites player history.
    historical_seeds = {
        [1916] = {
            [19] = {
                { c = 6, r = 9, shell = 2, wood = 1, dead = 1 },
                { c = 7, r = 9, shell = 2, wood = 1, dead = 1 },
                { c = 8, r = 10, shell = 2, wood = 1, dead = 0 },
                { c = 9, r = 9, shell = 1, wood = 0, dead = 1 },
            },
            [32] = {
                { c = 7, r = 9, shell = 2, wood = 1, dead = 1 },
                { c = 8, r = 10, shell = 2, wood = 1, dead = 1 },
                { c = 9, r = 10, shell = 1, wood = 0, dead = 0 },
            },
        },
        [1918] = {
            [19] = {
                { c = 6, r = 9, shell = 3, wood = 2, dead = 1 },
                { c = 7, r = 9, shell = 3, wood = 2, dead = 1 },
                { c = 8, r = 10, shell = 2, wood = 1, dead = 1 },
                { c = 9, r = 9, shell = 2, wood = 1, dead = 0 },
            },
            [32] = {
                { c = 7, r = 9, shell = 3, wood = 2, dead = 1 },
                { c = 8, r = 10, shell = 2, wood = 1, dead = 1 },
                { c = 9, r = 10, shell = 2, wood = 1, dead = 0 },
            },
        },
    },
}
