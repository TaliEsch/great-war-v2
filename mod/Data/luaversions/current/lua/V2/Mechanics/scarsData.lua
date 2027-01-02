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
---@field wet_cells? table<string, { frame: string, rows: table<integer, string> }>
---@field budgets table<string, ScarBudgetProfile>
---@field materials table<string, string>

---@type ScarsData
return {
    version = 1,
    -- Exact integer divisor of both Deep Front advances: 22400/1600 = 14 rows, 19200/1600 = 12 rows.
    cell_size = 1600,
    kv_prefix = 'df.sc',
    max_cells_per_field = 432, -- Paris: 24 columns by 18 rows, including the partial rim.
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
        panoramic = { half_x = 18620, half_y = 13660, clear_x = 17300, clear_y = 12620, shift_rows = 12 },
        broad = { half_x = 15740, half_y = 13860, clear_x = 14420, clear_y = 12820, shift_rows = 12 },
        inset = { half_x = 12620, half_y = 13860, clear_x = 11540, clear_y = 12820, shift_rows = 12 },
        narrow = { half_x = 12420, half_y = 15520, clear_x = 11060, clear_y = 14480, shift_rows = 14 },
    },
    -- South-first 1,600 u cells on the wide grid. X suppresses drawing, never damage.
    -- Clip each surveyed stream chord and pontoon centre to cells expanded by half
    -- its width + 160 u (rotated patch overhang <= 107 u, plus a 40 u map pixel).
    -- maps/noyon/noyon-d{0,1}.json streams; the Oise is south of the common strip.
    wet_cells = {
        ['38:1'] = {
            frame = 'wide',
            rows = {
                [0] = '...XXX...XXXXXXX..',
                [1] = '..XXX....XXXXXXXX.',
                [2] = '..XX......XX...XX.',
                [3] = '..XXX.....XXX..XX.',
                [4] = '..XXXX.....XXX..X.',
                [5] = '.XX.XXX.....XXXXX.',
                [6] = '.XX..XXX......XXXX',
                [7] = 'XX....XX.......XXX',
                [8] = 'X.....XX........XX',
                [9] = 'X.....XX........XX',
                [10] = '.....XXX..........',
                [11] = '....XXX...........',
                [12] = 'XXXXXX............',
                [13] = 'XXXXX.............',
            },
        },
        ['38:2'] = {
            frame = 'wide',
            rows = {
                [6] = 'X.................',
                [7] = 'XXX...............',
                [8] = '.XXX..............',
                [9] = '..XXX.............',
                [10] = '...XXX............',
                [11] = '....XXX...........',
                [12] = '......XXXX........',
                [13] = '........XXX.......',
                [14] = '.........XXXXXX...',
                [15] = '...........XXXXXXX',
                [16] = '.................X',
            },
        },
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
