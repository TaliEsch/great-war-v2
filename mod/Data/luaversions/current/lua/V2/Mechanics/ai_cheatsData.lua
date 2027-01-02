-- Pure read-only data for V2 AI Cheat delta-on-stock presets (`V2/Mechanics/ai_cheatsData.lua`).
-- Grounded verbatim in stock `GameConstants.xml` (`ProgressiveCampaignDifficultyInfo`).
-- Stock difficulty XML stays 100% untouched: on `'preset'` nothing acts, and explicit player
-- overrides apply only the delta (`chosen_mult / stock_mult`) on top of stock (including < 1.0
-- when disabling Hard/VeryHard bonuses). Difficulty: 0=Recruit, 1=Trainee, 2=Soldier,
-- 3=Veteran (Hard), 4=Elite (Very Hard).

return {
    schema = 1,
    mod_id = 'v2_ai_cheats',
    kv_key = 'v2.ai_cheats',
    -- Exact stock ProgressiveCampaignDifficultyInfo AI multipliers per difficulty index (0..4).
    -- Stock AIStrategicSupplyConvertMultiplier is 1.0 on all difficulties (0..4), whereas battle
    -- supply (AIStrategicSupplyCorpsMultiplier/BaseMultiplier) scales 1.0/1.0/1.0/1.10/1.50.
    stock_mults = {
        [0] = { gold = 1.0, strat_supply = 1.0, strat_supply_convert = 1.0, health = 1.0, damage = 1.0 },
        [1] = { gold = 1.0, strat_supply = 1.0, strat_supply_convert = 1.0, health = 1.0, damage = 1.0 },
        [2] = { gold = 1.0, strat_supply = 1.0, strat_supply_convert = 1.0, health = 1.0, damage = 1.0 },
        [3] = { gold = 1.10, strat_supply = 1.10, strat_supply_convert = 1.0, health = 1.25, damage = 1.0 },
        [4] = { gold = 1.50, strat_supply = 1.50, strat_supply_convert = 1.0, health = 1.50, damage = 1.50 },
    },
    defaults = {
        gold_bonus = 'preset',
        supply_bonus = 'preset',
        health_bonus = 'preset',
        damage_bonus = 'preset',
        free_vision = false,
        free_tech = false,
        relaxed_limits = false,
        fast_reinforce = false,
    },
    valid_enums = {
        gold_bonus = { preset = true, off = true, ['10'] = true, ['25'] = true, ['50'] = true },
        supply_bonus = { preset = true, off = true, ['25'] = true, ['50'] = true },
        health_bonus = { preset = true, off = true, ['25'] = true, ['50'] = true },
        damage_bonus = { preset = true, off = true, ['25'] = true, ['50'] = true },
    },
    enum_mult = {
        off = 1.0,
        ['10'] = 1.10,
        ['25'] = 1.25,
        ['50'] = 1.50,
    },
    -- Delta EffectGenerators keyed by "<stock_pct>:<chosen_pct>" (chosen/stock - 1).
    -- Omitted when chosen == stock (exact no-op on top of untouched stock XML).
    health_delta_gens = {
        ['0:25'] = 'V2_AI_Cheat_Health_P25',
        ['0:50'] = 'V2_AI_Cheat_Health_P50',
        ['25:0'] = 'V2_AI_Cheat_Health_M20',
        ['25:50'] = 'V2_AI_Cheat_Health_P20',
        ['50:0'] = 'V2_AI_Cheat_Health_M33',
        ['50:25'] = 'V2_AI_Cheat_Health_M17',
    },
    damage_delta_gens = {
        ['0:25'] = 'V2_AI_Cheat_Damage_P25',
        ['0:50'] = 'V2_AI_Cheat_Damage_P50',
        ['50:0'] = 'V2_AI_Cheat_Damage_M33',
        ['50:25'] = 'V2_AI_Cheat_Damage_M17',
    },
    -- Hook parameters when `relaxed_limits` or `fast_reinforce` is enabled.
    relaxed = {
        build_cap = 4,
        support_stack = 5,
        extra_support_caps = 2,
        wait_turns = 0,
        max_active_tanks = 8,
        max_wave_size = 15,
    },
    fast_reinforce = {
        defense_tick_s = 2.5,
        defense_pulse = 2.5,
        burst_count = 2,
    },
}
