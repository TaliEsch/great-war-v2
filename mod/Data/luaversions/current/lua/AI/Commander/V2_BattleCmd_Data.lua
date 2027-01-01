-- Readable doctrine data, XML weapon/trench geometry, Supply defaults, and tech profiles
-- for the unified Battle Commander (`new-battle-commander` OpenSpec).
-- Pure `stds.v2` data module: zero globals, zero top-level `require`, SaveLoad-safe constants.

local M = {}

M.VERSION = 1

-- Liveness watchdog, overrun guard, and memory decay constants (MERGE #12).
M.LIVENESS_TIMEOUT_S = 20.0
M.OVERRUN_CEILING_MS = 8.0
M.OVERRUN_MAX_CONSECUTIVE = 3
M.PLAN_BEAT_S = 4.0
M.SECTOR_BEAT_S = 2.0
M.GROUP_BEAT_S = 1.0
M.OWNER_LOCK_S = 8.0
M.TIE_EQUIVALENCE_BAND = 0.10
M.RESERVE_SHIFT_HYSTERESIS_S = 15.0
M.UNCOMMITTED_FAR_DIST_U = 3500
M.UNCOMMITTED_FAR_NEED_WEIGHT = 0.35
M.LONE_TANK_NEED_WEIGHT = 0.25
M.TANK_LEASH_U = 600
M.ACCOUNTED_MASS_RAID_FLOOR = 0.50
M.HOLD_CLOCK_WINDOW_S = 120

-- Fog-of-war contact memory decay (seconds) and minimum confidence to target.
M.INTEL_HALF_LIFE_MOBILE_S = 20.0
M.INTEL_HALF_LIFE_STATIC_S = 60.0
M.INTEL_MIN_TARGET_CONF = 0.20

-- Difficulty adjusts ONLY decision beat reaction cadence (never Supply, fog, or stats).
M.DIFFICULTY_CADENCE = {
    Easy = 1.35,
    Normal = 1.00,
    Hard = 0.85,
    VeryHard = 0.75,
}

-- Verified XML firing trench tiers (pre-battle upgrades only; no in-battle upgrade).
M.TRENCH_TIERS = {
    [1] = {
        prefix = 'FIRING_TRENCH_BASIC',
        tech = nil,
        price = 2,
        range_u = 3200,
        half_arc_deg = 60,
        cover_mult = 0.60,
        suppress_immune = false,
    },
    [2] = {
        prefix = 'TRENCH_TRIANGLE_TEST',
        tech = 'TECH_TWAR_TrenchEngineer_1',
        price = 20,
        range_u = 3400,
        half_arc_deg = 60,
        cover_mult = 0.40,
        suppress_immune = true,
    },
    [3] = {
        prefix = 'FIRING_TRENCH_ADVANCED',
        tech = 'TECH_TWAR_TrenchEngineer_2',
        price = 30,
        range_u = 3500,
        half_arc_deg = 60,
        cover_mult = 0.20,
        suppress_immune = true,
    },
}

-- Verified XML weapon sectors (MG spurs invert facing by +180 deg per Trench_Spur_MG_*.xml).
M.WEAPON_ARCS = {
    spur_mg = { range_u = 4000, min_range_u = 0, half_arc_deg = 60, flip_facing = true },
    turret_mg = { range_u = 4000, min_range_u = 0, half_arc_deg = 70, flip_facing = false },
    fort_mg = { range_u = 4000, min_range_u = 0, half_arc_deg = 180, flip_facing = false },
    fort_cannon = { range_u = 2400, min_range_u = 0, half_arc_deg = 180, flip_facing = false },
    field_cannon = { range_u = 4000, min_range_u = 0, half_arc_deg = 70, flip_facing = false },
    mortar_stokes = { range_u = 4400, min_range_u = 500, half_arc_deg = 180, flip_facing = false },
    mortar_german = { range_u = 5000, min_range_u = 500, half_arc_deg = 180, flip_facing = false },
    artillery = { range_u = 14000, min_range_u = 0, half_arc_deg = 180, flip_facing = false },
}

-- Canonical XML research tech keys.
M.TECHS = {
    trench_l2 = 'TECH_TWAR_TrenchEngineer_1',
    trench_l3 = 'TECH_TWAR_TrenchEngineer_2',
    wire = 'TECH_TWAR_FieldDeter_1',
    razorwire = 'TECH_TWAR_FieldDeter_3',
    mortar = 'TECH_TWAR_IndirectWeapon_1',
    concrete_mortar = 'TECH_TWAR_IndirectWeapon_3',
    concrete_mg = 'TECH_TWAR_AutoWeapons_3',
    sniper = 'TECH_INFCOM_SniperTraining',
    bunker = 'TECH_TWAR_StagingArea_1',
    smoke = 'TECH_MECH_OrdersSmokeRounds',
    rolling_barrage = 'TECH_MECH_OrdersRollingBarrage',
    gas = 'TECH_MECH_GasShells',
    siege_arty = 'TECH_MECH_AdvArtillery_1',
    air_1 = 'TECH_AIRSUP_FlightTech_1',
    air_2 = 'TECH_AIRSUP_FlightTech_2',
    tank_1 = 'TECH_MECH_MechWarfare_1',
    flame = 'TECH_INFCOM_FlameWarfare',
}

-- Initial Supply bucket defaults (data-driven; replaceable by defence/attack study tuning).
M.SUPPLY_BUCKETS = {
    defend = {
        reserve_floor_share = 0.40,
        reserve_floor_min = 180,
        earthworks_share = 0.23,
        firepower_share = 0.18,
        upgrades_share = 0.12,
        mobile_share = 0.07,
    },
    attack = {
        reserve_floor_share = 0.60,
        reserve_floor_min = 250,
        earthworks_share = 0.12,
        firepower_share = 0.08,
        upgrades_share = 0.08,
        mobile_share = 0.12,
    },
}

-- Doctrine posture weights modulated by research level and uneven bias (ahead/even/behind).
M.POSTURE_WEIGHTS = {
    ahead = {
        boldness = 1.15,
        counterattack_ratio = 0.85,
        clock_hold_window_s = 60,
        prefer_reverse_slope = 0.85,
    },
    even = {
        boldness = 1.00,
        counterattack_ratio = 1.00,
        clock_hold_window_s = 60,
        prefer_reverse_slope = 1.00,
    },
    behind = {
        boldness = 0.75,
        counterattack_ratio = 1.25,
        clock_hold_window_s = 90,
        prefer_reverse_slope = 1.35,
    },
}

-- FireSupportDesk priority order (higher number = higher priority).
M.FIRE_PRIORITY = {
    counter_balloon = 95,
    counter_mg = 90,
    smoke_screen = 85,
    barrage_lift = 80,
    pin_target = 70,
    gas_cluster = 60,
    anti_clump = 55,
    seal_lost_flag = 50,
}

M.GAS_FRIENDLY_SAFE_RADIUS_U = 1000
M.GAS_MIN_SUPPLY = 220
M.HE_FRIENDLY_SAFE_RADIUS_U = 350
M.BALLOON_RETRACT_RANGE_U = 5000
M.AIR_REACTIVE_PURSE_SHARE = 0.25
M.AIR_LOCKOUT_WEATHERS = { Rain = true, HeavyFog = true }

-- Reinforcement batching rules (never trickle single companies into beaten ground).
M.REINFORCE = {
    min_batch = 2,
    max_batch = 4,
    company_cost_estimate = 30,
    reserve_keep_supply = 90,
}

-- Objective ceasefire thresholds (MERGE #11: never quit ahead/tied or after one stall).
M.CEASEFIRE = {
    min_elapsed_s = 300,
    max_live_companies = 3,
    max_reserve_companies = 2,
    min_supply_floor = 60,
}

-- Unit-trait classification patterns (clean built-in defaults; optional external OTT hooks extend).
M.UNIT_TRAIT_PATTERNS = {
    { token = 'STORMTROOPER', role = 'infantry', class = 'assault', slot = 'lead_assault', storm = true },
    { token = 'PIONEER', role = 'infantry', class = 'assault', slot = 'lead_wire', storm = true },
    { token = 'BELGIAN', role = 'infantry', class = 'line', slot = 'reserve_trench', morale_hold = true },
    { token = 'ELITE', role = 'infantry', class = 'assault', slot = 'lead_assault', sniper = true },
    { token = 'TANK', role = 'tank', class = 'assault', slot = 'lead_assault', armor = true },
    { token = 'ARTILLERY', role = 'artillery', class = 'fire_support', slot = 'overwatch' },
    { token = 'FIELD_GUN', role = 'artillery', class = 'fire_support', slot = 'overwatch' },
    { token = 'BALLOON', role = 'support', class = 'fire_support', slot = 'overwatch' },
    { token = 'AIRCRAFT', role = 'support', class = 'fire_support', slot = 'overwatch' },
}

return M
