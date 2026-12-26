-- Stage 5 Pure Static Data: Design-C Tactical Trench Siting Doctrine, Faction Roster & Prices.
-- Pure read-only plain Lua 5.1 table: zero engine calls, zero difficulty scaling
-- (full AI strength at every difficulty), zero free Supply supplements.

---@class V2TrenchBeltShares
---@field front number
---@field support number
---@field reserve number
---@field hq number

---@class V2TrenchPersonaTilt
---@field front_delta number
---@field support_delta number
---@field reserve_delta number
---@field hq_delta number
---@field budget_delta number
---@field mortar_share number

---@class V2TrenchFactionTypes
---@field heavy_arty string
---@field light_arty string
---@field mortar string
---@field balloon string

---@class V2TrenchSitingData
---@field schema integer
---@field default_prices table<string, integer>
---@field faction_types table<string, V2TrenchFactionTypes>
---@field fixed_jitter number
---@field fixed_comm_ratio number
---@field attack_budget_pct number
---@field defend_budget_pct number
---@field min_budget_pct number
---@field max_budget_pct number
---@field displaced_bonus_supply integer
---@field displaced_bonus_segments integer
---@field belt_profiles table<string, V2TrenchBeltShares>
---@field persona_tilts table<string, V2TrenchPersonaTilt>
---@field clearance table<string, number>
---@field arty_spacing number
---@field spur_spacing number
---@field wire_min_dist number
---@field wire_max_dist number
---@field wire_ahead_min number
---@field crowd_dist number
---@field default_mortar_share number

---@type V2TrenchSitingData
return {
    schema = 1,
    -- Verified stock TacticalPrice values from xml/Objects/Prototype_Test/*.xml.
    default_prices = {
        FIRING_TRENCH_BASIC = 2,
        COMMUNICATION_TRENCH = 2,
        GRID_PLACE_BARBWIRE = 7,
        GRID_PLACE_RAZORWIRE = 15,
        TRENCH_SPUR_MG = 30,
        TRENCH_SPUR_MORTAR = 30,
        TRENCH_ARTILLERY_LIGHT = 70,
        TRENCH_ARTILLERY_HEAVY = 90,
        TRENCH_SPUR_OBS_BALLOON = 150,
    },
    -- Verified build-17044257 faction ObjectType names (matching V2/Roster.lua).
    faction_types = {
        Faction1 = {
            heavy_arty = 'TRENCH_ARTILLERY_COMPANY_BRITISH_00',
            light_arty = 'TRENCH_ARTILLERY_COMPANY_FRENCH_75_00',
            mortar = 'TRENCH_SPUR_MORTAR_STOKES',
            balloon = 'TRENCH_SPUR_OBS_BALLOON_ALLIES',
        },
        Faction2 = {
            heavy_arty = 'TRENCH_ARTILLERY_COMPANY_GERMAN_00',
            light_arty = 'TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00',
            mortar = 'TRENCH_SPUR_MORTAR_GERMAN',
            balloon = 'TRENCH_SPUR_OBS_BALLOON_CP',
        },
    },
    -- Full strength at every difficulty (zero difficulty queries).
    fixed_jitter = 0.18,
    fixed_comm_ratio = 0.75,
    attack_budget_pct = 0.30,
    defend_budget_pct = 0.46,
    min_budget_pct = 0.22,
    max_budget_pct = 0.50,
    displaced_bonus_supply = 24,
    displaced_bonus_segments = 12,
    belt_profiles = {
        attack = { front = 0.60, support = 0.25, reserve = 0.10, hq = 0.05 },
        early_1914 = { front = 0.58, support = 0.27, reserve = 0.10, hq = 0.05 },
        mid_1916 = { front = 0.38, support = 0.32, reserve = 0.20, hq = 0.10 },
        displaced_1916 = { front = 0.34, support = 0.30, reserve = 0.24, hq = 0.12 },
        late_elastic = { front = 0.26, support = 0.34, reserve = 0.25, hq = 0.15 },
    },
    -- Bounded doctrinal tilts aligned with Stage 4 locked-pole personas (zero stat cheats).
    persona_tilts = {
        IRON_BASTION = {
            front_delta = 0.08,
            support_delta = 0.00,
            reserve_delta = -0.05,
            hq_delta = -0.03,
            budget_delta = 0.02,
            mortar_share = 0.35,
        },
        ELASTIC_COUNTERPUNCHER = {
            front_delta = -0.08,
            support_delta = 0.00,
            reserve_delta = 0.05,
            hq_delta = 0.03,
            budget_delta = 0.00,
            mortar_share = 0.30,
        },
        OPERATIONAL_OPPORTUNIST = {
            front_delta = 0.00,
            support_delta = -0.02,
            reserve_delta = 0.02,
            hq_delta = 0.00,
            budget_delta = -0.06,
            mortar_share = 0.25,
        },
        SIEGE_BREAKER = {
            front_delta = -0.02,
            support_delta = 0.06,
            reserve_delta = -0.02,
            hq_delta = -0.02,
            budget_delta = 0.02,
            mortar_share = 0.55,
        },
    },
    clearance = {
        TRENCH = 900,
        COMM = 450,
        WIRE = 450,
        SPUR = 350,
        HQ = 1200,
        ARTY = 1000,
        ARTY_HEAVY = 1000,
        ARTY_LIGHT = 1000,
        BALLOON = 1000,
        BUNKER = 900,
        OTHER = 900,
    },
    arty_spacing = 2400,
    spur_spacing = 2200,
    wire_min_dist = 700,
    wire_max_dist = 2200,
    wire_ahead_min = 400,
    crowd_dist = 2200,
    default_mortar_share = 0.35,
}
