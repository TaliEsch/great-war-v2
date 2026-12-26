-- Stage 2/M3 Pure Static Data: Pre-battle artillery purchase & bombardment planning,
-- fog-legal siege-fire targeting, sector defence-floor / assault-role partitioning,
-- and stock-override diagnostics.
-- Pure read-only plain data: zero engine calls, zero free Supply supplements,
-- zero level-scaled caps, and bounded 15% persona tilts for the 4 Stage 4 personas.

---@class V2PrebattleCosts
---@field light_arty integer
---@field heavy_arty integer
---@field siege_barrage integer
---@field rolling integer
---@field smoke integer
---@field gas integer
---@field airburst integer
---@field light_suppress integer
---@field heavy_area integer
---@field bombardment_day integer

---@class V2PrebattleInvariants
---@field free_supply_supplement integer
---@field persona_tilt_max number
---@field siege_cooldown_s number
---@field enemy_arty_target_priority integer
---@field stock_arty_target_priority integer

---@class V2PrebattleEraSpec
---@field id 'early'|'mid'|'late'
---@field has_light_arty boolean
---@field has_heavy_arty boolean
---@field has_siege boolean
---@field has_rolling boolean
---@field has_smoke boolean
---@field has_gas boolean
---@field has_airburst boolean
---@field has_stormtroopers boolean
---@field max_light integer
---@field max_heavy integer
---@field max_bombardment_days integer

---@class V2PrebattlePlanTuning
---@field live_reserve_floor_offense integer
---@field live_reserve_floor_defense integer
---@field live_reserve_fraction_offense number
---@field live_reserve_fraction_defense number
---@field max_bombardment_days integer
---@field defense_max_bombardment_days integer
---@field offense_light_base number
---@field offense_heavy_base number
---@field offense_bombardment_base number
---@field defense_light_base number
---@field defense_heavy_base number
---@field defense_bombardment_base number
---@field light_diminishing number
---@field heavy_diminishing number
---@field bombardment_diminishing number
---@field concrete_heavy_bonus number
---@field concrete_bombardment_bonus number
---@field max_concrete_bonus number
---@field min_efficiency_offense number
---@field min_efficiency_defense number
---@field bombardment_min_batteries integer

---@class V2SiegeTuning
---@field cost integer
---@field cooldown_s number
---@field min_massed_infantry integer
---@field cluster_radius number
---@field min_score number
---@field massed_infantry_base_score number
---@field massed_infantry_per_company number
---@field work_spotted_bonus number
---@field work_spotted_cap integer
---@field hp_weight number
---@field axis_proximity_radius number
---@field axis_proximity_bonus number
---@field work_scores table<string, number>

---@class V2PartitionTuning
---@field min_defenders_per_threatened_sector integer
---@field enemy_arty_target_priority integer
---@field stock_arty_target_priority integer
---@field assault_patterns string[]
---@field defender_patterns string[]
---@field non_defender_patterns string[]

---@class V2PrebattlePersonaTilt
---@field light_mult number
---@field heavy_mult number
---@field bombardment_mult number
---@field defense_arty_mult number
---@field siege_work_mult number

---@class V2PrebattleData
---@field schema integer
---@field invariants V2PrebattleInvariants
---@field costs V2PrebattleCosts
---@field eras table<string, V2PrebattleEraSpec>
---@field prebattle V2PrebattlePlanTuning
---@field siege V2SiegeTuning
---@field partition V2PartitionTuning
---@field persona_order string[]
---@field personas table<string, V2PrebattlePersonaTilt>

---@type V2PrebattleData
return {
    schema = 1,
    invariants = {
        free_supply_supplement = 0,
        persona_tilt_max = 0.15,
        siege_cooldown_s = 200.0,
        enemy_arty_target_priority = 3,
        stock_arty_target_priority = 7,
    },
    -- Verified stock TacticalPrice / fire-support Supply costs (zero free supplements).
    costs = {
        light_arty = 70,
        heavy_arty = 90,
        siege_barrage = 200,
        rolling = 14,
        smoke = 10,
        gas = 80,
        airburst = 70,
        light_suppress = 6,
        heavy_area = 8,
        bombardment_day = 60,
    },
    -- Era-true availability matrix (1914-15 Early, 1916 Mid, 1917-18 Late).
    eras = {
        early = {
            id = 'early',
            has_light_arty = true,
            has_heavy_arty = true,
            has_siege = false,
            has_rolling = false,
            has_smoke = false,
            has_gas = false,
            has_airburst = false,
            has_stormtroopers = false,
            max_light = 3,
            max_heavy = 2,
            max_bombardment_days = 2,
        },
        mid = {
            id = 'mid',
            has_light_arty = true,
            has_heavy_arty = true,
            has_siege = true,
            has_rolling = true,
            has_smoke = false,
            has_gas = true,
            has_airburst = false,
            has_stormtroopers = false,
            max_light = 4,
            max_heavy = 3,
            max_bombardment_days = 4,
        },
        late = {
            id = 'late',
            has_light_arty = true,
            has_heavy_arty = true,
            has_siege = true,
            has_rolling = true,
            has_smoke = true,
            has_gas = true,
            has_airburst = true,
            has_stormtroopers = true,
            max_light = 4,
            max_heavy = 4,
            max_bombardment_days = 4,
        },
    },
    -- Honest Supply-scored pre-battle planning parameters (replaces stock 3/3/1 + 75% 4-day roll).
    prebattle = {
        live_reserve_floor_offense = 180,
        live_reserve_floor_defense = 220,
        live_reserve_fraction_offense = 0.30,
        live_reserve_fraction_defense = 0.45,
        max_bombardment_days = 4,
        defense_max_bombardment_days = 2,
        offense_light_base = 82.0,
        offense_heavy_base = 104.0,
        offense_bombardment_base = 88.0,
        defense_light_base = 96.0,
        defense_heavy_base = 76.0,
        defense_bombardment_base = 58.0,
        light_diminishing = 0.55,
        heavy_diminishing = 0.60,
        bombardment_diminishing = 0.48,
        concrete_heavy_bonus = 0.12,
        concrete_bombardment_bonus = 0.10,
        max_concrete_bonus = 0.36,
        min_efficiency_offense = 0.55,
        min_efficiency_defense = 0.62,
        bombardment_min_batteries = 1,
    },
    -- Fog-legal siege-fire target scoring (gated solely by Supply >= 200 and cooldown == 0).
    siege = {
        cost = 200,
        cooldown_s = 200.0,
        min_massed_infantry = 3,
        cluster_radius = 900.0,
        min_score = 350.0,
        massed_infantry_base_score = 860.0,
        massed_infantry_per_company = 220.0,
        work_spotted_bonus = 120.0,
        work_spotted_cap = 3,
        hp_weight = 0.50,
        axis_proximity_radius = 3600.0,
        axis_proximity_bonus = 150.0,
        -- Bare wire is omitted: never spend a 200-Supply siege barrage on wire alone.
        work_scores = {
            HQ = 1100.0,
            SPUR_MG_CONCRETE = 950.0,
            SPUR_MORTAR_CONCRETE = 900.0,
            FORT_TURRET = 850.0,
            FIRING_TRENCH = 750.0,
            BUNKER = 700.0,
            CONTROL_POINT = 650.0,
            SPUR_MG = 420.0,
            SPUR_MORTAR = 400.0,
        },
    },
    -- Sector defence floors, stormtrooper/grenadier assault reservation, and raised arty priority.
    partition = {
        min_defenders_per_threatened_sector = 1,
        enemy_arty_target_priority = 3,
        stock_arty_target_priority = 7,
        assault_patterns = { 'STORM', 'GRENADIER', 'RAIDER', 'STOSS', 'ASSAULT' },
        defender_patterns = { 'INF', 'RIFLE', 'MG', 'MACHINEGUN', 'GARRISON', 'TRENCH_GUARD' },
        non_defender_patterns = { 'TANK', 'ARMOR', 'ARTY', 'ARTILLERY', 'HOWITZER', 'BALLOON', 'AIR', 'PLANE' },
    },
    persona_order = {
        'IRON_BASTION',
        'ELASTIC_COUNTERPUNCHER',
        'OPERATIONAL_OPPORTUNIST',
        'SIEGE_BREAKER',
    },
    -- Bounded +/-15% tilts (strictly within [0.85, 1.15]) for the 4 Stage 4 personas.
    personas = {
        IRON_BASTION = {
            light_mult = 1.05,
            heavy_mult = 1.10,
            bombardment_mult = 0.95,
            defense_arty_mult = 1.15,
            siege_work_mult = 1.05,
        },
        ELASTIC_COUNTERPUNCHER = {
            light_mult = 1.15,
            heavy_mult = 0.90,
            bombardment_mult = 0.92,
            defense_arty_mult = 1.00,
            siege_work_mult = 0.95,
        },
        OPERATIONAL_OPPORTUNIST = {
            light_mult = 1.12,
            heavy_mult = 0.88,
            bombardment_mult = 0.85,
            defense_arty_mult = 0.90,
            siege_work_mult = 0.92,
        },
        SIEGE_BREAKER = {
            light_mult = 0.92,
            heavy_mult = 1.15,
            bombardment_mult = 1.15,
            defense_arty_mult = 1.05,
            siege_work_mult = 1.15,
        },
    },
}
