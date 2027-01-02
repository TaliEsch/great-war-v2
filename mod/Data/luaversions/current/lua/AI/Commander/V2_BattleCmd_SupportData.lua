-- XML-verified fire-support, balloon, tank-coordination, and pre-battle support tables
-- extending `V2_BattleCmd_Data.lua` (single unified doctrine contract; zero conflicting copies).
-- Pure `stds.v2` data module: zero globals, zero `require`, zero RNG, SaveLoad-safe constants.

local M = {
    version = 2,

    -- Verified artillery cast abilities (cost, cooldown, active pulse window, blast & FF radii).
    -- Blast radii are 1200-1450 u; FF clearances exceed blast radius + infantry movement margin.
    weapons = {
        light_suppress = {
            id = 'light_suppress',
            ability = 'UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM',
            battery_class = 'light',
            cost = 6,
            cooldown_s = 10.0,
            expiration_s = 20.0,
            lockout_s = 30.0,
            delay_s = 3.0,
            duration_s = 20.0,
            radius = 1200.0,
            min_range = 1300.0,
            max_range = 17500.0,
            ff_open_radius = 1350.0,
            ff_trench_radius = 1250.0,
            tech = nil,
            is_gas = false,
            is_smoke = false,
            is_airburst = false,
            suppresses = true,
            anti_armor = false,
            breaches_wire = true,
        },
        heavy_area = {
            id = 'heavy_area',
            ability = 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM',
            battery_class = 'heavy',
            cost = 8,
            cooldown_s = 60.0,
            expiration_s = 20.0,
            lockout_s = 80.0,
            delay_s = 4.0,
            duration_s = 20.0,
            radius = 1300.0,
            min_range = 2500.0,
            max_range = 20000.0,
            ff_open_radius = 1450.0,
            ff_trench_radius = 1350.0,
            tech = nil,
            is_gas = false,
            is_smoke = false,
            is_airburst = false,
            suppresses = true,
            anti_armor = true,
            breaches_wire = true,
        },
        rolling = {
            id = 'rolling',
            ability = 'UNIVERSAL_ARTILLERY_ROLLING_BARRAGE_ABILITY_ITEM',
            battery_class = 'light',
            cost = 14,
            cooldown_s = 10.0,
            expiration_s = 20.0,
            lockout_s = 30.0,
            delay_s = 3.5,
            duration_s = 20.0,
            radius = 1400.0,
            step_dist = 900.0,
            steps = 4,
            step_interval_s = 5.5,
            min_range = 1300.0,
            max_range = 17500.0,
            ff_open_radius = 1550.0,
            ff_trench_radius = 1400.0,
            tech = 'TECH_MECH_OrdersRollingBarrage',
            is_gas = false,
            is_smoke = false,
            is_airburst = false,
            suppresses = true,
            anti_armor = false,
            breaches_wire = true,
        },
        smoke = {
            id = 'smoke',
            ability = 'UNIVERSAL_ARTILLERY_SMOKE_SHOT_ATTACK_ABILITY_ITEM',
            battery_class = 'light',
            cost = 10,
            cooldown_s = 20.0,
            expiration_s = 5.0,
            lockout_s = 25.0,
            delay_s = 2.5,
            duration_s = 60.0,
            radius = 1350.0,
            min_range = 1300.0,
            max_range = 17500.0,
            ff_open_radius = 0.0,
            ff_trench_radius = 0.0,
            tech = 'TECH_MECH_OrdersSmokeRounds',
            is_gas = false,
            is_smoke = true,
            is_airburst = false,
            suppresses = false,
            anti_armor = false,
            breaches_wire = false,
        },
        airburst = {
            id = 'airburst',
            ability = 'UNIVERSAL_ARTILLERY_AIR_BURST_ATTACK_ABILITY_ITEM',
            battery_class = 'heavy',
            cost = 70,
            cooldown_s = 120.0,
            expiration_s = 5.0,
            lockout_s = 125.0,
            delay_s = 3.5,
            duration_s = 5.0,
            radius = 1350.0,
            min_range = 2500.0,
            max_range = 20000.0,
            ff_open_radius = 1500.0,
            ff_trench_radius = 1400.0,
            min_supply = 200,
            tech = 'TECH_MECH_TimedExplShells',
            is_gas = false,
            is_smoke = false,
            is_airburst = true,
            suppresses = true,
            anti_armor = false,
            breaches_wire = false,
        },
        gas = {
            id = 'gas',
            ability = 'UNIVERSAL_ARTILLERY_GAS_ATTACK_ABILITY_ITEM',
            battery_class = 'heavy',
            cost = 80,
            cooldown_s = 90.0,
            expiration_s = 5.0,
            lockout_s = 95.0,
            delay_s = 4.0,
            duration_s = 60.0,
            radius = 1450.0,
            min_range = 2500.0,
            max_range = 20000.0,
            ff_open_radius = 1650.0,
            ff_trench_radius = 1650.0,
            min_supply = 260,
            tech = 'TECH_MECH_GasShells',
            is_gas = true,
            is_smoke = false,
            is_airburst = false,
            suppresses = false,
            anti_armor = false,
            breaches_wire = false,
        },
        siege = {
            id = 'siege',
            ability = 'UNIVERSAL_SIEGE_ARTILLERY_TACTICAL_COMBAT_BARRAGE_ABILITY_ITEM',
            battery_class = 'siege',
            cost = 200,
            cooldown_s = 200.0,
            expiration_s = 16.0,
            lockout_s = 216.0,
            delay_s = 5.0,
            duration_s = 16.0,
            radius = 1400.0,
            min_range = 0.0,
            max_range = 30000.0,
            ff_open_radius = 1600.0,
            ff_trench_radius = 1500.0,
            min_supply = 650,
            tech = 'TECH_MECH_AdvArtillery_1',
            requires_siege_count = true,
            is_gas = false,
            is_smoke = false,
            is_airburst = false,
            suppresses = true,
            anti_armor = true,
            breaches_wire = true,
        },
    },

    -- Verified aircraft missions (Harassment excludes hard L2/L3/HQ trenches;
    -- Bombing Run costs 90 Supply and targets structures/tanks on offense only).
    aircraft = {
        recon = {
            id = 'recon',
            role = 'RECON',
            cost = 15,
            tech = 'TECH_AIRSUP_FlightTech_1',
            refill_s = 120.0,
            offense_only = false,
            cooldown_s = 45.0,
        },
        air_superiority = {
            id = 'air_superiority',
            role = 'AIR_SUPERIORITY',
            cost = 30,
            tech = 'TECH_AIRSUP_FlightTech_1',
            intercept_radius = 4500.0,
            duration_s = 35.0,
            refill_s = 120.0,
            offense_only = false,
            cooldown_s = 20.0,
        },
        balloon_busting = {
            id = 'balloon_busting',
            role = 'BALLOON_BUSTING',
            cost = 45,
            tech = 'TECH_AIRSUP_MissionBalloon',
            refill_s = 120.0,
            offense_only = false,
            cooldown_s = 60.0,
        },
        harassment = {
            id = 'harassment',
            role = 'HARASSMENT',
            cost = 60,
            tech = 'TECH_AIRSUP_MissionHarrass',
            refill_s = 120.0,
            offense_only = true,
            excludes_hard_trenches = true,
            min_supply = 200,
            cooldown_s = 60.0,
        },
        bombing_run = {
            id = 'bombing_run',
            role = 'BOMBING_RUN',
            cost = 90,
            tech = 'TECH_AIRSUP_FlightTech_2',
            refill_s = 120.0,
            offense_only = true,
            structures_and_tanks_only = true,
            min_supply = 650,
            cooldown_s = 120.0,
        },
    },

    -- Fire discipline parameters (shared thresholds are bound from `V2_BattleCmd_Data` in `build_config`).
    discipline = {
        double_tap_window_s = 20.0,
        double_tap_radius = 1000.0,
        heavy_split_offset_u = 420.0,
        heavy_split_min_sep_u = 350.0,
        barrage_lead_window_s = 12.0,
        smoke_min_ray_len = 800.0,
        smoke_ray_frac = 0.60,
        smoke_reapply_margin_s = 8.0,
        smoke_active_radius = 1350.0,
        gas_min_cluster = 3,
        gas_cluster_radius = 1200.0,
        gas_active_radius = 1450.0,
        cb_confirm_count = 2,
        cb_confirm_radius = 700.0,
        cb_acoustic_ttl_s = 90.0,
        min_supply_floor = 40,
        emergency_smoke_floor = 10,
        plentiful_supply = 550,
        default_infantry_speed = 200.0,
    },

    -- 4-tier gas HP damage ladder against FilterTech 0..3.
    gas_filter_mult = {
        [0] = { Tear = 1.0, Chlorine = 1.0, Phosgene = 1.0, Mustard = 1.0 },
        [1] = { Tear = 0.0, Chlorine = 0.7, Phosgene = 1.0, Mustard = 1.0 },
        [2] = { Tear = 0.0, Chlorine = 0.0, Phosgene = 0.7, Mustard = 1.0 },
        [3] = { Tear = 0.0, Chlorine = 0.0, Phosgene = 0.0, Mustard = 0.7 },
    },

    -- Balloon safety, AA screening, reactive fighter purse cap, and recon fallback.
    balloon = {
        deploy_ability = 'UNIVERSAL_Observation_Balloon_Deploy_Undeploy_Ability_Item',
        retract_triggers = {
            BALLOON_BUSTING = true,
            AIR_SUPERIORITY = true,
        },
        reraise_clear_delay_s = 20.0,
        aa_screen_radius = 4000.0,
        aa_max_single_sorties = 1,
        reactive_air_window_s = 180.0,
        recon_fallback_interval_s = 75.0,
        aa_spur_cost = 18,
        aa_spur_tech = 'TECH_AIRSUP_InterrupterGear',
    },

    -- Tank-infantry leashing and anti-tank defence discipline (weapon arcs come from `V2_BattleCmd_Data`).
    tanks = {
        standoff_min_u = 2200.0,
        standoff_max_u = 2800.0,
        at_avoid_margin_u = 450.0,
        lone_tank_escort_radius_u = 1800.0,
        max_tanks_per_wave = 3,
        wire_crush_radius_u = 360.0,
    },

    -- Pre-battle bombardment (90 Supply/day for 5-7% hit chance -> surplus only) and mines.
    -- Mines (`UNDERMINE_MOAB_00`) stay switched off (`undermine_enabled = false`) by default.
    prebattle = {
        bombardment_cost_per_day = 90,
        bombardment_max_days = 2,
        bombardment_max_per_siege = 2,
        bombardment_reserve_floor = 850,
        bombardment_min_supply = 1050,
        bombardment_min_enemy_works = 4,
        bombardment_tech = 'TECH_MECH_AdvArtillery_1',
        undermine_enabled = false,
        undermine_cost = 500,
        undermine_reserve_floor = 350,
        undermine_radius = 1200.0,
        undermine_cp_clearance = 1400.0,
        undermine_ff_clearance = 1400.0,
        undermine_offset_x = 480.0,
        undermine_tech = 'TECH_TWAR_DeathFromBelow',
        support_reserve_floor = 250,
        battery_split_min_sep_u = 2400.0,
        balloon_cost = 150,
        balloon_min_supply = 450,
    },

    -- Silent-front recon cadence (contact half-lives and min confidence come from `V2_BattleCmd_Data`).
    intel = {
        silent_front_recon_s = 90.0,
    },

    -- Verified build-17044257 ObjectStates.xml tech & weather keys scanned on live players.
    scan_techs = {
        'TECH_MECH_OrdersRollingBarrage',
        'TECH_MECH_OrdersSmokeRounds',
        'TECH_MECH_GasShells',
        'TECH_MECH_TimedExplShells',
        'TECH_MECH_AdvArtillery_1',
        'TECH_MECH_MobileArty_3',
        'TECH_AIRSUP_FlightTech_1',
        'TECH_AIRSUP_FlightTech_2',
        'TECH_AIRSUP_MissionBalloon',
        'TECH_AIRSUP_MissionHarrass',
        'TECH_AIRSUP_InterrupterGear',
        'TECH_TWAR_GasWeaponry_1',
        'TECH_TWAR_GasWeaponry_2',
        'TECH_TWAR_GasWeaponry_3',
        'TECH_TWAR_DeathFromBelow',
        'TECH_TWAR_TrenchEngineer_1',
        'TECH_TWAR_TrenchEngineer_2',
        'TECH_TWAR_AutoWeapons_3',
        'TECH_TWAR_IndirectWeapon_3',
        'TECH_TWAR_StagingArea_1',
    },

    scan_weather = {
        'TacticalRainAircraftLockout',
        'TacticalHeavyFogLockout',
        'TacticalFOWRevealRangeDecrease',
        'BlizzardFOWRevealRangeDecrease',
        'HeavyStormsArtilleryBlock',
        'TacticalMuddyGround',
        'TacticalArtilleryDamageReduced',
    },
}

local function shallow_copy(src)
    local out = {}
    for k, v in pairs(src) do
        out[k] = v
    end
    return out
end

-- Bind `V2_BattleCmd_Data` as the single source of truth for all shared doctrine constants.
function M.build_config(base_data)
    local disc = shallow_copy(M.discipline)
    disc.ff_he_open_radius = base_data.HE_FRIENDLY_SAFE_RADIUS_U
    disc.ff_he_trench_radius = base_data.HE_TRENCH_SAFE_RADIUS_U
    disc.ff_gas_radius = base_data.GAS_FRIENDLY_SAFE_RADIUS_U
    disc.ff_siege_radius = M.weapons.siege.ff_open_radius
    disc.gas_min_supply = base_data.GAS_MIN_SUPPLY

    local bal = shallow_copy(M.balloon)
    bal.retract_threat_radius = base_data.BALLOON_RETRACT_RANGE_U
    bal.reactive_air_purse_cap_frac = base_data.AIR_REACTIVE_PURSE_SHARE

    local pb = shallow_copy(M.prebattle)
    if type(base_data.FEATURES) == 'table' and base_data.FEATURES.undermining ~= nil then
        pb.undermine_enabled = base_data.FEATURES.undermining == true
    end

    local tks = shallow_copy(M.tanks)
    tks.max_lead_over_escort_u = base_data.TANK_LEASH_U
    tks.lone_tank_garrison_weight = base_data.LONE_TANK_NEED_WEIGHT
    tks.fort_cannon_range_u = base_data.WEAPON_ARCS.fort_cannon.range_u
    tks.fort_cannon_half_arc_deg = base_data.WEAPON_ARCS.fort_cannon.half_arc_deg
    tks.field_cannon_range_u = base_data.WEAPON_ARCS.field_cannon.range_u
    tks.field_cannon_half_arc_deg = base_data.WEAPON_ARCS.field_cannon.half_arc_deg

    local intel = shallow_copy(M.intel)
    intel.half_life_mobile_s = base_data.INTEL_HALF_LIFE_MOBILE_S
    intel.half_life_fixed_s = base_data.INTEL_HALF_LIFE_STATIC_S
    intel.min_confidence = base_data.INTEL_MIN_TARGET_CONF
    intel.accounted_mass_recon_thresh = base_data.ACCOUNTED_MASS_RAID_FLOOR

    return {
        version = M.version,
        base = base_data,
        weapons = M.weapons,
        aircraft = M.aircraft,
        priorities = base_data.FIRE_PRIORITY,
        weather_lockouts = {
            air = base_data.AIR_LOCKOUT_WEATHERS,
            balloon = base_data.BALLOON_LOCKOUT_WEATHERS,
            artillery = base_data.ARTILLERY_LOCKOUT_WEATHERS,
            mud_arty_half_dmg = base_data.MUD_ARTY_HALF_DMG_WEATHERS,
        },
        discipline = disc,
        gas_filter_mult = M.gas_filter_mult,
        balloon = bal,
        tanks = tks,
        prebattle = pb,
        intel = intel,
        scan_techs = M.scan_techs,
        scan_weather = M.scan_weather,
        max_log_history = base_data.MAX_LOG_HISTORY,
    }
end

return M
