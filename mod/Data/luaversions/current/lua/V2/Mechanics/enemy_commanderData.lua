-- Pure static persona and yield-ground tuning data for the Stage 1 Enemy Commander.
---@class V2PersonaSpec
---@field id string
---@field key string
---@field yield_willingness number
---@field min_comm_trenches integer
---@field retake_min_reserves integer
---@field retake_delay_s integer
---@field allow_def_bomber boolean

---@class V2EnemyCommanderData
---@field order string[]
---@field personas table<string, V2PersonaSpec>
---@field stop_feed_pressure number
---@field withdraw_pressure number
---@field reserve_low integer
---@field reserve_high integer
---@field def_arty_min_supply integer
---@field min_comm_floor integer
---@field yield_decay_s integer
---@field other_sector_bleed_min number

---@type V2EnemyCommanderData
return {
    order = {
        'IRON_BASTION',
        'SIEGE_BREAKER',
        'OPERATIONAL_OPPORTUNIST',
        'ELASTIC_COUNTERPUNCHER',
    },
    personas = {
        IRON_BASTION = {
            id = 'IRON_BASTION',
            key = 'bastion',
            yield_willingness = 0.20,
            min_comm_trenches = 6,
            retake_min_reserves = 3,
            retake_delay_s = 25,
            allow_def_bomber = false,
        },
        SIEGE_BREAKER = {
            id = 'SIEGE_BREAKER',
            key = 'siege',
            yield_willingness = 0.45,
            min_comm_trenches = 5,
            retake_min_reserves = 3,
            retake_delay_s = 20,
            allow_def_bomber = false,
        },
        OPERATIONAL_OPPORTUNIST = {
            id = 'OPERATIONAL_OPPORTUNIST',
            key = 'opportunist',
            yield_willingness = 0.70,
            min_comm_trenches = 4,
            retake_min_reserves = 2,
            retake_delay_s = 18,
            allow_def_bomber = false,
        },
        ELASTIC_COUNTERPUNCHER = {
            id = 'ELASTIC_COUNTERPUNCHER',
            key = 'elastic',
            yield_willingness = 0.90,
            min_comm_trenches = 5,
            retake_min_reserves = 2,
            retake_delay_s = 12,
            allow_def_bomber = false,
        },
    },
    stop_feed_pressure = 0.45,
    withdraw_pressure = 0.72,
    reserve_low = 2,
    reserve_high = 6,
    def_arty_min_supply = 120,
    min_comm_floor = 4,
    yield_decay_s = 60,
    other_sector_bleed_min = 1.5,
}
