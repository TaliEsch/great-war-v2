-- Stage 4 Pure Static Data: Four Locked-Pole AI General Personas & Decaying Habit Weights.
-- Pure read-only plain data: zero engine calls, zero stat cheats (`1.0x` damage/health/supply),
-- zero defensive bombers, bounded 15% fire-support margin, and `[0.85, 1.30]` habit adaptation.
--
-- Locked doctrinal poles (6/6 pairs strictly distinct):
--   IRON_BASTION            : front_wall | none_hold | airburst_smoke_heavy | single
--   ELASTIC_COUNTERPUNCHER  : thin_front_deep_reserve | immediate | rolling_bomber_light | spread
--   OPERATIONAL_OPPORTUNIST : austere_screen | none_withdraw | light_rolling | flank_seam
--   SIEGE_BREAKER           : mortar_killbox | wait_for_arty_then_retake | heavy_siege_gas | breakthrough

---@class V2PersonaLockedPoles
---@field trench_posture string
---@field counterattack_style string
---@field fire_support_focus string
---@field sector_concentration string

---@class V2PersonaAttackDoctrine
---@field axis_cp_mult number
---@field axis_concrete_avoid_mult number
---@field wire_breach_weight number
---@field call_off_loss_mult number

---@class V2GeneralPersonaSpec
---@field id string
---@field label string
---@field locked_poles V2PersonaLockedPoles
---@field fire_prefs string[]
---@field allow_def_bomber boolean
---@field attack V2PersonaAttackDoctrine
---@field strategic_buildings table<string, number>

---@class V2HabitSpec
---@field doctrine_w number
---@field axis_w number
---@field wire_breach_w number
---@field tech_w number
---@field persona_mult table<string, number>

---@class V2GeneralPersonasData
---@field schema integer
---@field order string[]
---@field invariants table<string, any>
---@field personas table<string, V2GeneralPersonaSpec>
---@field habits table<string, V2HabitSpec>

---@type V2GeneralPersonasData
return {
    schema = 1,
    order = {
        'IRON_BASTION',
        'ELASTIC_COUNTERPUNCHER',
        'OPERATIONAL_OPPORTUNIST',
        'SIEGE_BREAKER',
    },
    invariants = {
        persona_margin = 0.15,
        habit_weight_min = 0.85,
        habit_weight_max = 1.30,
        habit_decay = 0.85,
        call_off_mult_min = 0.90,
        call_off_mult_max = 1.15,
        allow_def_bomber = false,
        damage_mult = 1.0,
        health_mult = 1.0,
        supply_mult = 1.0,
    },
    personas = {
        IRON_BASTION = {
            id = 'IRON_BASTION',
            label = 'Iron Bastion',
            locked_poles = {
                trench_posture = 'front_wall',
                counterattack_style = 'none_hold',
                fire_support_focus = 'airburst_smoke_heavy',
                sector_concentration = 'single',
            },
            fire_prefs = { 'smoke', 'airburst', 'heavy_area', 'light_suppress' },
            allow_def_bomber = false,
            attack = {
                axis_cp_mult = 1.05,
                axis_concrete_avoid_mult = 1.10,
                wire_breach_weight = 1.00,
                call_off_loss_mult = 0.95,
            },
            strategic_buildings = {
                SupplyDepot = 1.20,
                Hospital = 1.25,
                Canteen = 1.10,
                Airfield = 0.90,
                Garage = 0.90,
                SafeHouse = 0.95,
            },
        },
        ELASTIC_COUNTERPUNCHER = {
            id = 'ELASTIC_COUNTERPUNCHER',
            label = 'Elastic Counter-Puncher',
            locked_poles = {
                trench_posture = 'thin_front_deep_reserve',
                counterattack_style = 'immediate',
                fire_support_focus = 'rolling_bomber_light',
                sector_concentration = 'spread',
            },
            fire_prefs = { 'rolling', 'bomber_offense', 'light_suppress', 'heavy_area' },
            allow_def_bomber = false,
            attack = {
                axis_cp_mult = 1.15,
                axis_concrete_avoid_mult = 1.20,
                wire_breach_weight = 1.05,
                call_off_loss_mult = 1.00,
            },
            strategic_buildings = {
                SupplyDepot = 1.00,
                Hospital = 0.95,
                Canteen = 0.95,
                Airfield = 1.25,
                Garage = 1.25,
                SafeHouse = 1.00,
            },
        },
        OPERATIONAL_OPPORTUNIST = {
            id = 'OPERATIONAL_OPPORTUNIST',
            label = 'Operational Opportunist',
            locked_poles = {
                trench_posture = 'austere_screen',
                counterattack_style = 'none_withdraw',
                fire_support_focus = 'light_rolling',
                sector_concentration = 'flank_seam',
            },
            fire_prefs = { 'light_suppress', 'rolling', 'smoke', 'heavy_area' },
            allow_def_bomber = false,
            attack = {
                axis_cp_mult = 0.95,
                axis_concrete_avoid_mult = 1.25,
                wire_breach_weight = 0.95,
                call_off_loss_mult = 0.90,
            },
            strategic_buildings = {
                SupplyDepot = 1.25,
                Hospital = 0.95,
                Canteen = 0.90,
                Airfield = 1.10,
                Garage = 0.95,
                SafeHouse = 1.25,
            },
        },
        SIEGE_BREAKER = {
            id = 'SIEGE_BREAKER',
            label = 'Siege Breaker',
            locked_poles = {
                trench_posture = 'mortar_killbox',
                counterattack_style = 'wait_for_arty_then_retake',
                fire_support_focus = 'heavy_siege_gas',
                sector_concentration = 'breakthrough',
            },
            fire_prefs = { 'heavy_area', 'siege', 'gas', 'light_suppress' },
            allow_def_bomber = false,
            attack = {
                axis_cp_mult = 1.20,
                axis_concrete_avoid_mult = 0.90,
                wire_breach_weight = 1.25,
                call_off_loss_mult = 1.12,
            },
            strategic_buildings = {
                SupplyDepot = 1.10,
                Hospital = 1.15,
                Canteen = 1.20,
                Airfield = 0.90,
                Garage = 1.05,
                SafeHouse = 0.90,
            },
        },
    },
    -- Observable player-habit adaptation targets (strictly bounded within [0.85, 1.30]).
    -- Scales ONLY doctrine/axis/wire-breach/tech preferences — never combat stats or Supply.
    habits = {
        balanced = {
            doctrine_w = 1.00,
            axis_w = 1.00,
            wire_breach_w = 1.00,
            tech_w = 1.00,
            persona_mult = {
                IRON_BASTION = 1.00,
                ELASTIC_COUNTERPUNCHER = 1.00,
                OPERATIONAL_OPPORTUNIST = 1.00,
                SIEGE_BREAKER = 1.00,
            },
        },
        reckless_flank_rush = {
            doctrine_w = 1.18,
            axis_w = 1.22,
            wire_breach_w = 0.92,
            tech_w = 1.08,
            persona_mult = {
                IRON_BASTION = 1.05,
                ELASTIC_COUNTERPUNCHER = 1.28,
                OPERATIONAL_OPPORTUNIST = 0.90,
                SIEGE_BREAKER = 0.92,
            },
        },
        feint_and_ambush = {
            doctrine_w = 1.15,
            axis_w = 0.90,
            wire_breach_w = 1.00,
            tech_w = 1.12,
            persona_mult = {
                IRON_BASTION = 1.28,
                ELASTIC_COUNTERPUNCHER = 0.88,
                OPERATIONAL_OPPORTUNIST = 1.05,
                SIEGE_BREAKER = 1.08,
            },
        },
        fortified_turtling = {
            doctrine_w = 1.22,
            axis_w = 1.12,
            wire_breach_w = 1.28,
            tech_w = 1.20,
            persona_mult = {
                IRON_BASTION = 0.88,
                ELASTIC_COUNTERPUNCHER = 0.92,
                OPERATIONAL_OPPORTUNIST = 1.16,
                SIEGE_BREAKER = 1.28,
            },
        },
        attrition_grind = {
            doctrine_w = 1.12,
            axis_w = 1.15,
            wire_breach_w = 1.08,
            tech_w = 1.15,
            persona_mult = {
                IRON_BASTION = 1.16,
                ELASTIC_COUNTERPUNCHER = 0.92,
                OPERATIONAL_OPPORTUNIST = 1.28,
                SIEGE_BREAKER = 0.90,
            },
        },
    },
}
