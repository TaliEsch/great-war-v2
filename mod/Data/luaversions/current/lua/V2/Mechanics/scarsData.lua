-- Static constants and performance budgets for Battle Scars (pure data, zero engine calls).
-- Realistic-only ground and woods look (OWNER-DECISIONS 28 Dec 15:18 UTC): cover/movement/sight
-- never change, new visits without fighting start clean (no seeded late-start scars), unapproved
-- fallen/wrecks/crosses are not emitted, and render bounds match carry.lua:452-454.
---@class ScarFrameSpec
---@field half_x integer
---@field half_y integer
---@field clear_x integer
---@field clear_y integer
---@field shift_rows integer

---@class ScarBudgetProfile
---@field max_patches integer
---@field max_craters integer
---@field max_active_decals integer

---@class ScarsData: V2RuleData
---@field version integer
---@field cell_size integer
---@field kv_prefix string
---@field max_cells_per_field integer
---@field max_packet_bytes integer
---@field save_chunk_bytes integer
---@field max_shell integer
---@field max_wood integer
---@field max_dead integer
---@field max_quiet integer
---@field frames table<string, ScarFrameSpec>
---@field budgets table<string, ScarBudgetProfile>
---@field materials table<string, string>

---@type ScarsData
return {
    version = 1,
    -- Exact integer divisor of both Deep Front advances: 22400/1600 = 14 rows, 19200/1600 = 12 rows.
    cell_size = 1600,
    kv_prefix = 'df.sc',
    max_cells_per_field = 400,
    max_packet_bytes = 8192,
    -- Keep every saved Lua string strictly under V2/Util.copy's 128 B bound and the 253 B autosave cap.
    save_chunk_bytes = 120,
    max_shell = 7,
    max_wood = 3,
    max_dead = 3,
    max_quiet = 15,
    -- Playable half-extents, inner render margins, and exact 1,600 u advance rows (14 = 22,400 u; 12 = 19,200 u).
    frames = {
        wide = { half_x = 13660, half_y = 15520, clear_x = 12540, clear_y = 14480, shift_rows = 14 },
        standard = { half_x = 12440, half_y = 15520, clear_x = 11080, clear_y = 14480, shift_rows = 14 },
        compact = { half_x = 12620, half_y = 13860, clear_x = 11580, clear_y = 12820, shift_rows = 12 },
    },
    -- Realistic-only ground budgets (normal vs weak PC decal limits).
    budgets = {
        normal = {
            max_patches = 160,
            max_craters = 140,
            max_active_decals = 450,
        },
        weak = {
            max_patches = 80,
            max_craters = 60,
            max_active_decals = 250,
        },
    },
    -- Stock ShadowBlobMaterials.xml ground materials first by name.
    materials = {
        belt = 'Shadowblob_Strategic_Map_Frontline_Craters',
        crater = 'Shadowblob_Bump_Crater_01',
        mud = 'Shadowblob_Bump_Crater_Mud_00',
        scorch = 'Shadowblob_Generic_Scortch_Mark',
        aged = 'Shadowblob_Bump_Test',
    },
}
