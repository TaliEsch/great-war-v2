-- Stage 6a + 6b Strategic Enemy Commander constants (gq-ai-desk-3 Arm C + gq-ai-desk-4 Arm N).
-- Pure read-only plain data: zero engine calls, zero difficulty-scaled nerfs.

return {
    schema = 1,
    -- Stage 6a cashflow & economic health parameters
    default_base_income = 1000,
    income_per_region = 14,
    default_owned_regions = 40,
    default_supply_chunk = 500,
    ema_alpha = 0.65,
    econ_health_min = 0.15,
    econ_health_max = 1.25,
    major_income_share = 0.50,
    inf_cost_mult_floor = 1.50,
    upgrade_reserve_mult = 1.50,
    -- Stage 6a four mandatory safety rails (ablation-proven in gq-ai-desk-3)
    rail_max_attack_corps = 12,
    rail_min_defense_floor = 1,
    rail_min_defense_ceil = 2,
    rail_default_support_stack = 3,
    -- Default unit cost fallbacks when buildable list is empty
    default_inf_cost = 100,
    default_tank_cost = 800,
    default_arty_cost = 900,
    default_air_cost = 600,
    default_front_count = 10,
    default_inf_total = 40,
    default_min_attack_corps = 4,
    default_supply_assault_min = 500,
    default_supply_desired_min = 1500,
    default_def_ratio = 0.50,
    default_pri_mult = 2.50,
    -- Stage 6b three mandatory safety rails & XML-grounded building parameters (gq-ai-desk-4)
    rail_default_build_cap = 2,
    heat_decay = 0.70,
    heat_attacked_bonus = 0.80,
    heat_star_loss_weight = 0.45,
    heat_enemy_decay = 0.50,
    heat_floor = 0.05,
    -- Exact XML depot capacity by tier (Strategic_Structure_Objects.xml)
    depot_cap = {
        [0] = 0,
        [1] = 400,
        [2] = 600,
        [3] = 800,
        [4] = 1000,
        [5] = 1200,
    },
    -- Incremental corps supply bonus per tier for Airfield / Garage (5 -> 10 -> 25)
    corps_supply_delta = {
        [1] = 5,
        [2] = 5,
        [3] = 15,
    },
    building_priorities = {
        SupplyDepot = 1,
        Hospital = 2,
        Airfield = 3,
        Garage = 4,
        Canteen = 5,
        SafeHouse = 6,
    },
    nw_gold_value = 130.0,
    safehouse_min_round = 20,
    safehouse_sabotage_round = 29,
}
