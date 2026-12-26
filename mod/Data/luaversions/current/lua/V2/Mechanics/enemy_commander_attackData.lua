-- Pure static Stage 2 Enemy Commander attack planner, stock XML artillery economics,
-- era capability matrix, and passiveness bug-fix constants.
---@class V2FireSupportSpec
---@field id string
---@field ability string
---@field cost integer
---@field cooldown_s number
---@field delay_s number
---@field duration_s number
---@field inf_dmg number
---@field spur_dmg number
---@field role 'suppress'|'kill'|'rolling'|'smoke'|'gas'|'airburst'|'siege'|'bomber'
---@field tech? string

---@class V2EraSpec
---@field id 'early'|'mid'|'late'
---@field has_tanks boolean
---@field has_aircraft boolean
---@field has_gas boolean
---@field has_rolling boolean
---@field has_smoke boolean
---@field has_airburst boolean
---@field has_siege boolean
---@field has_bombers boolean
---@field has_stormtroopers boolean

---@class V2AttackCommanderData
---@field fire_support table<string, V2FireSupportSpec>
---@field eras table<string, V2EraSpec>
---@field work_ranges table<string, number>
---@field infantry_speed number
---@field contact_range number
---@field timing_lead_window_s number
---@field timing_min_before_range_s number
---@field axis_radius number
---@field min_wave_size integer
---@field max_wave_size integer
---@field wave_reserve_floor integer
---@field hq_max_garrison integer
---@field min_arty_supply integer
---@field heavy_plentiful_supply integer
---@field persona_margin number
---@field persona_fire_prefs table<string, string[]>
---@field max_recon_ticks integer
---@field max_prep_ticks integer
---@field wave_stall_ticks integer
---@field empty_axis_ticks integer
---@field empty_cp_ticks integer
---@field suppression_ttl_ticks integer
---@field smoke_ttl_ticks integer
---@field wounded_retreat_hp_frac number
---@field call_off_loss_threshold number
---@field call_off_max_stalls integer
---@field call_off_collapse_losses number
---@field rebuild_min_ticks integer
---@field rebuild_max_ticks integer
---@field rebuild_min_infantry integer
---@field rebuild_min_supply integer
---@field flank_pin_min_dist number
---@field flank_pin_min_supply integer
---@field water_speed_mult number
---@field rain_speed_mult number
---@field min_speed_mult number
---@field water_axis_penalty number
---@field cover_axis_bonus number
---@field max_stall_scale number

---@type V2AttackCommanderData
return {
    -- Exact stock values from XML Effects/Artillery_Cast_Ability_Generators.xml.
    fire_support = {
        light_suppress = {
            id = 'light_suppress',
            ability = 'UNIVERSAL_LIGHT_ARTILLERY_SUPPRESSION_BARRAGE_ABILITY_ITEM',
            cost = 6,
            cooldown_s = 10.0,
            delay_s = 2.0,
            duration_s = 20.0,
            inf_dmg = 0.2,
            spur_dmg = 3.0,
            role = 'suppress',
        },
        heavy_area = {
            id = 'heavy_area',
            ability = 'UNIVERSAL_ARTILLERY_AREA_BARRAGE_ABILITY_ITEM',
            cost = 8,
            cooldown_s = 60.0,
            delay_s = 3.0,
            duration_s = 20.0,
            inf_dmg = 1.5,
            spur_dmg = 10.0,
            role = 'kill',
        },
        rolling = {
            id = 'rolling',
            ability = 'UNIVERSAL_ARTILLERY_ROLLING_BARRAGE_ABILITY_ITEM',
            cost = 14,
            cooldown_s = 10.0,
            delay_s = 3.0,
            duration_s = 20.0,
            inf_dmg = 0.2,
            spur_dmg = 3.0,
            role = 'rolling',
            tech = 'TECH_MECH_OrdersRollingBarrage',
        },
        smoke = {
            id = 'smoke',
            ability = 'UNIVERSAL_ARTILLERY_SMOKE_SHOT_ATTACK_ABILITY_ITEM',
            cost = 10,
            cooldown_s = 20.0,
            delay_s = 3.0,
            duration_s = 60.0,
            inf_dmg = 0.0,
            spur_dmg = 0.0,
            role = 'smoke',
            tech = 'TECH_MECH_OrdersSmokeRounds',
        },
        airburst = {
            id = 'airburst',
            ability = 'UNIVERSAL_ARTILLERY_AIR_BURST_ATTACK_ABILITY_ITEM',
            cost = 70,
            cooldown_s = 120.0,
            delay_s = 3.0,
            duration_s = 60.0,
            inf_dmg = 1.5,
            spur_dmg = 3.0,
            role = 'airburst',
            tech = 'TECH_MECH_TimedExplShells',
        },
        gas = {
            id = 'gas',
            ability = 'UNIVERSAL_ARTILLERY_GAS_ATTACK_ABILITY_ITEM',
            cost = 80,
            cooldown_s = 90.0,
            delay_s = 8.0,
            duration_s = 60.0,
            inf_dmg = 1.0,
            spur_dmg = 0.0,
            role = 'gas',
            tech = 'TECH_MECH_GasShells',
        },
        siege = {
            id = 'siege',
            ability = 'UNIVERSAL_SIEGE_ARTILLERY_TACTICAL_COMBAT_BARRAGE_ABILITY_ITEM',
            cost = 200,
            cooldown_s = 200.0,
            delay_s = 12.0,
            duration_s = 16.0,
            inf_dmg = 1000.0,
            spur_dmg = 1000.0,
            role = 'siege',
            tech = 'TECH_MECH_AdvArtillery_1',
        },
        bomber_offense = {
            id = 'bomber_offense',
            ability = 'BOMBING_RUN',
            cost = 300,
            cooldown_s = 140.0,
            delay_s = 4.0,
            duration_s = 10.0,
            inf_dmg = 20.0,
            spur_dmg = 20.0,
            role = 'bomber',
            tech = 'TECH_AIRSUP_FlightTech_2',
        },
    },
    -- Era-true campaign mixes (stock Skirmish presets ignore era; sim/offline test all 3).
    eras = {
        early = {
            id = 'early',
            has_tanks = false,
            has_aircraft = false,
            has_gas = false,
            has_rolling = false,
            has_smoke = false,
            has_airburst = false,
            has_siege = false,
            has_bombers = false,
            has_stormtroopers = false,
        },
        mid = {
            id = 'mid',
            has_tanks = true,
            has_aircraft = true,
            has_gas = true,
            has_rolling = true,
            has_smoke = false,
            has_airburst = false,
            has_siege = true,
            has_bombers = false,
            has_stormtroopers = false,
        },
        late = {
            id = 'late',
            has_tanks = true,
            has_aircraft = true,
            has_gas = true,
            has_rolling = true,
            has_smoke = true,
            has_airburst = true,
            has_siege = true,
            has_bombers = true,
            has_stormtroopers = true,
        },
    },
    -- Exact stock turret/trench engagement ranges (Objects/Prototype_Test/*.xml).
    work_ranges = {
        SPUR_MG_CONCRETE = 4000,
        SPUR_MG = 4000,
        SPUR_MORTAR_CONCRETE = 5000,
        SPUR_MORTAR = 5000,
        FORT_TURRET = 4000,
        FIRING_TRENCH = 2400,
        CONTROL_POINT = 2400,
        WIRE = 1400,
        BUNKER = 2400,
        HQ = 2600,
    },
    infantry_speed = 200.0,
    contact_range = 650.0,
    timing_lead_window_s = 8.0,
    timing_min_before_range_s = -2.0,
    axis_radius = 3600.0,
    min_wave_size = 3,
    max_wave_size = 12,
    wave_reserve_floor = 4,
    hq_max_garrison = 2,
    min_arty_supply = 40,
    heavy_plentiful_supply = 450,
    persona_margin = 0.15,
    persona_fire_prefs = {
        SIEGE_BREAKER = { 'heavy_area', 'siege', 'gas', 'light_suppress' },
        IRON_BASTION = { 'smoke', 'airburst', 'heavy_area', 'light_suppress' },
        OPERATIONAL_OPPORTUNIST = { 'light_suppress', 'rolling', 'smoke', 'heavy_area' },
        ELASTIC_COUNTERPUNCHER = { 'rolling', 'bomber_offense', 'light_suppress', 'heavy_area' },
    },
    max_recon_ticks = 3,
    max_prep_ticks = 8,
    wave_stall_ticks = 60,
    -- Non-CP axis reached with zero enemies within contact range hands on after 3 ticks; CPs allow capture time.
    empty_axis_ticks = 3,
    empty_cp_ticks = 15,
    -- Light suppression lasts 20 s; 12 ticks (24 s) re-suppresses active threats without double-firing.
    suppression_ttl_ticks = 12,
    -- Smoke lasts 60 s; 28 ticks (56 s) keeps continuous cover over crossings without double-smoking.
    smoke_ttl_ticks = 28,
    wounded_retreat_hp_frac = 0.25,
    -- Losses that buy ground are fine; call off failing pushes that burn companies without gain.
    call_off_loss_threshold = 5.0,
    call_off_max_stalls = 2,
    call_off_collapse_losses = 2.5,
    rebuild_min_ticks = 20,
    rebuild_max_ticks = 60,
    rebuild_min_infantry = 5,
    rebuild_min_supply = 150,
    flank_pin_min_dist = 3500.0,
    flank_pin_min_supply = 80,
    -- Stock Region_Water_00 (-50% MaxSpeed) and Rainy Season (-25% MaxSpeed) terrain/weather scaling.
    water_speed_mult = 0.50,
    rain_speed_mult = 0.75,
    min_speed_mult = 0.25,
    water_axis_penalty = 900.0,
    cover_axis_bonus = 250.0,
    max_stall_scale = 2.0,
}
