-- Static constants and owner-ruled limits for Held Ground (persistent flag carry-over).
-- Owner ruling (26 Dec 2026): at most 4 infantry companies per carried flag, 0 tanks,
-- 180 s forward spawn lockout from battle start (unlocking early on recapture).
---@class HeldGroundCPMeta
---@field default_side 'F1'|'F2'
---@field region string
---@field code string

---@class HeldGroundData: V2RuleData
---@field version integer
---@field forward_cap_per_flag integer
---@field max_forward_tanks integer
---@field spawn_lock_seconds integer
---@field area_radius integer
---@field cp_score_value integer
---@field max_fields integer
---@field kv_prefix string
---@field nobuild_state string
---@field setup_state_max_str integer
---@field ai_context_enabled boolean
---@field exempt_work_prefixes string[]
---@field removable_work_prefixes string[]
---@field cp_order string[]
---@field control_points table<string, HeldGroundCPMeta>
---@field code_to_cp table<string, string>
---@field hq_objects table<string, 'F1'|'F2'>
---@field home_regions table<string, 'F1'|'F2'>
---@field sides table<string, boolean>
---@field tank_needles string[]
---@field tank_exclude_needles string[]

---@type HeldGroundData
return {
    version = 1,
    forward_cap_per_flag = 4,
    max_forward_tanks = 0,
    spawn_lock_seconds = 180,
    -- Shared radius for non-owner no-deploy and neither-side no-build (Capturable_Strategic_Location_Marker.xml:583).
    area_radius = 2200,
    cp_score_value = 800,
    -- Only the current depth can carry flags. Keep one such field per region.
    max_fields = 105,
    kv_prefix = 'df.hg',
    -- Additive replicated ObjectState applied to carried CPs during Pre-Battle setup only.
    nobuild_state = 'V2_HeldGroundNoBuild',
    -- SaveLoad-safe plain-string/key bound (ARCHITECTURE.md / P107d <= 253 B cap).
    setup_state_max_str = 128,
    -- Enabled now that AI VM carries V2_SetHeldGroundContext in V2_BestAI_Tactical.lua.
    ai_context_enabled = true,
    exempt_work_prefixes = {
        'CAPTURE_POINT_',
        'REINFORCEMENT_',
    },
    -- Strict allowlist of buildable tactical field works (verified against stock Faction1/Faction2 XML).
    -- Unrecognized Building objects (forts, houses, props, HQs, CPs, markers) are never removed.
    removable_work_prefixes = {
        'FIRING_TRENCH_',
        'COMMUNICATION_TRENCH_',
        'TRENCH_TRIANGLE_',
        'TRENCH_RESERVE_BUNKER',
        'TRENCH_SPUR_',
        'TRENCH_ARTILLERY_',
        'TRENCH_LIGHT_FIELD_GUN_',
        'GRID_PLACE_BARBWIRE',
        'GRID_PLACE_RAZORWIRE',
        'UNDERMINE_MOAB',
    },
    -- Stock CP object names and matching Capturable_Region_* names (verified across all 12 1916 SOBs).
    -- F1 = Allied (Faction1), F2 = German (Faction2). Symmetric: either side may hold the other's flag.
    cp_order = {
        'CAPTURE_POINT_ALLIED_01_000',
        'CAPTURE_POINT_ALLIED_02_000',
        'CAPTURE_POINT_ALLIED_03_000',
        'CAPTURE_POINT_GERMAN_01_000',
        'CAPTURE_POINT_GERMAN_02_000',
        'CAPTURE_POINT_GERMAN_03_000',
    },
    control_points = {
        CAPTURE_POINT_ALLIED_01_000 = {
            default_side = 'F1',
            region = 'Capturable_Region_Allied_01',
            code = 'A1',
        },
        CAPTURE_POINT_ALLIED_02_000 = {
            default_side = 'F1',
            region = 'Capturable_Region_Allied_02',
            code = 'A2',
        },
        CAPTURE_POINT_ALLIED_03_000 = {
            default_side = 'F1',
            region = 'Capturable_Region_Allied_03',
            code = 'A3',
        },
        CAPTURE_POINT_GERMAN_01_000 = {
            default_side = 'F2',
            region = 'Capturable_Region_German_01',
            code = 'G1',
        },
        CAPTURE_POINT_GERMAN_02_000 = {
            default_side = 'F2',
            region = 'Capturable_Region_German_02',
            code = 'G2',
        },
        CAPTURE_POINT_GERMAN_03_000 = {
            default_side = 'F2',
            region = 'Capturable_Region_German_03',
            code = 'G3',
        },
    },
    code_to_cp = {
        A1 = 'CAPTURE_POINT_ALLIED_01_000',
        A2 = 'CAPTURE_POINT_ALLIED_02_000',
        A3 = 'CAPTURE_POINT_ALLIED_03_000',
        G1 = 'CAPTURE_POINT_GERMAN_01_000',
        G2 = 'CAPTURE_POINT_GERMAN_02_000',
        G3 = 'CAPTURE_POINT_GERMAN_03_000',
    },
    -- Command trenches (HQ) never carry over. Stock spelling omits 'E' in GERMAN_COMMAND_TRNCH.
    hq_objects = {
        PLAYER_COMMAND_TRENCH = 'F1',
        GERMAN_COMMAND_TRNCH = 'F2',
    },
    -- Home regions are strictly exempt from forward deployment caps and spawn lockouts.
    home_regions = {
        Capturable_Region_Allied_Home = 'F1',
        Capturable_Region_German_Home = 'F2',
    },
    sides = {
        F1 = true,
        F2 = true,
    },
    tank_needles = {
        'TANK',
        'MARK_I',
        'MARK_IV',
        'MARK_V',
        'FT17',
        'FT_17',
        'RENAULT',
        'ST_CHAMOND',
        'SCHNEIDER',
        'WHIPPET',
        'A7V',
    },
    tank_exclude_needles = {
        'ANTITANK',
        'ANTI_TANK',
        'ANTI-TANK',
        'AT_GUN',
        'ATGUN',
    },
}
