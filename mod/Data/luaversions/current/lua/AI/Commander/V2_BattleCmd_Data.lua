-- Readable doctrine data, XML weapon/trench geometry, Supply defaults, and tech profiles
-- for the unified Battle Commander (`new-battle-commander` OpenSpec).
-- Pure `stds.v2` data module: zero globals, zero top-level `require`, SaveLoad-safe constants.

local M = {}

M.VERSION = 1

-- Independent per-feature off-switches (shared contract: absent FEATURES or nil key = enabled;
-- explicit false disables ONLY that feature and retains the pre-feature baseline path).
M.FEATURES = {
    master_enabled = true,
    gap1_combat_orders = true,
    gap3_dynamic_roster = true,
    support_producers = true,
    prebattle_support = true,
    attack_orders = true,
    attack_groups = true,
    prebattle_siting = true,
    gap7_defence_tanks = true,
    gap10_surrender_ceasefire = true,
    gap11_difficulty_rpcs = true,
    undermining = false,
}

-- Liveness watchdog, compute overrun guard, and memory decay constants.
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

-- OWNER-DECISIONS.md (25 Dec): our AI plays at full strength at every difficulty
-- (no difficulty-based slowing, inaccuracy, or smaller waves; stock XML owns bonuses).
M.DIFFICULTY_CADENCE = {
    VeryEasy = 1.00,
    Easy = 1.00,
    Normal = 1.00,
    Hard = 1.00,
    VeryHard = 1.00,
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
    airburst = 'TECH_MECH_TimedExplShells',
    siege_arty = 'TECH_MECH_AdvArtillery_1',
    ammo_dump = 'TECH_MECH_MobileArty_3',
    air_1 = 'TECH_AIRSUP_FlightTech_1',
    air_2 = 'TECH_AIRSUP_FlightTech_2',
    air_balloon_bust = 'TECH_AIRSUP_MissionBalloon',
    air_harass = 'TECH_AIRSUP_MissionHarrass',
    air_aa_spur = 'TECH_AIRSUP_InterrupterGear',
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
    air_intercept = 92,
    smoke_screen = 91,
    counter_mg = 90,
    barrage_lift = 80,
    anti_tank = 75,
    pin_target = 70,
    seal_lost_flag = 65,
    gas_cluster = 60,
    anti_clump = 55,
    counter_battery = 48,
    wire_breach = 45,
    trench_harass = 35,
    recon = 30,
}

M.GAS_FRIENDLY_SAFE_RADIUS_U = 1650
M.GAS_MIN_SUPPLY = 260
M.HE_FRIENDLY_SAFE_RADIUS_U = 1450
M.HE_TRENCH_SAFE_RADIUS_U = 1350
M.BALLOON_RETRACT_RANGE_U = 5000
M.AIR_REACTIVE_PURSE_SHARE = 0.25
M.AIR_LOCKOUT_WEATHERS = {
    Rain = true,
    HeavyFog = true,
    TacticalRainAircraftLockout = true,
    TacticalHeavyFogLockout = true,
}
M.BALLOON_LOCKOUT_WEATHERS = {
    HeavyFog = true,
    TacticalHeavyFogLockout = true,
    TacticalFOWRevealRangeDecrease = true,
    BlizzardFOWRevealRangeDecrease = true,
}
M.ARTILLERY_LOCKOUT_WEATHERS = {
    HeavyStorms = true,
    HeavyStormsArtilleryBlock = true,
}
M.MUD_ARTY_HALF_DMG_WEATHERS = {
    Mud = true,
    TacticalMuddyGround = true,
    TacticalArtilleryDamageReduced = true,
}

-- Reinforcement batching rules (never trickle single companies into beaten ground).
M.REINFORCE = {
    min_batch = 2,
    max_batch = 4,
    company_cost_estimate = 30,
    reserve_keep_supply = 90,
}

-- Objective ceasefire/surrender thresholds (never quit while ahead/tied or after one stall).
M.CEASEFIRE = {
    min_elapsed_s = 300,
    max_live_companies = 3,
    max_reserve_companies = 2,
    min_supply_floor = 60,
    reoffer_cooldown_s = 300,
    stop_surrender_remaining_s = 210,
}

-- Combined-arms attack doctrine thresholds (Step 3, pure data, zero magic numbers).
M.ATTACK = {
    sector_radius_u = 2800.0,
    flag_capture_radius_u = 1450.0,
    trench_capture_radius_u = 2200.0,
    jump_off_band_u = 2600.0,
    barrage_lift_radius_u = 1050.0,
    mg_threat_radius_u = 4000.0,
    mortar_threat_radius_u = 4800.0,
    wire_block_radius_u = 1200.0,
    at_cannon_radius_u = 2500.0,
    infantry_speed_u = 150.0,
    crossing_speed_u = 115.0,
    stall_margin_s = 42.0,
    fire_cooldown_s = 22.0,
    fire_supply_floor = 160.0,
    prep_fire_supply_floor = 320.0,
    cp_base_score = 5000.0,
    hq_base_score = 1200.0,
    hq_breakthrough_bonus = 4500.0,
    dist_penalty_per_1000u = 240.0,
    mg_penalty = 950.0,
    concrete_mg_penalty = 1500.0,
    mortar_penalty = 420.0,
    wire_penalty = 240.0,
    spotted_defender_penalty = 720.0,
    flank_edge_bonus = 550.0,
    flank_rollup_bonus = 900.0,
    flank_rollup_dist_u = 5200.0,
    failed_axis_penalty = 7500.0,
    failed_axis_ttl_s = 110.0,
    own_line_threat_radius_u = 4600.0,
    hq_crisis_radius_u = 3800.0,
    max_line_holders = 3,
    crisis_holders = 4,
    retake_holders = 6,
    min_assault_size = 4,
    target_assault_size = 8,
    max_assault_size = 12,
    assault_share = 0.78,
    feint_min_available = 13,
    feint_size = 2,
    stage_ready_frac = 0.65,
    stage_max_s = 30.0,
    consolidate_min_s = 14.0,
    consolidate_max_s = 34.0,
    consolidate_foothold_n = 2,
    consolidate_garrison_n = 4,
    hold_detachment_per_flag = 2,
    call_off_loss_threshold = 5.5,
    call_off_stall_s = 64.0,
    rebuild_min_s = 18.0,
    rebuild_max_s = 34.0,
    fresh_hp_min = 0.50,
    shattered_hp_max = 0.25,
    retreat_hp_max = 0.15,
    walk_commit_s = 24.0,
    min_hq_push_reserve_frac = 0.30,
}

M.RETREAT_HP_MAX = 0.15
M.MAX_LOG_HISTORY = 200

return M
