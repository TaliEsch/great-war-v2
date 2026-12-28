-- Pure data table for the Winter Fog weather rule (Tali 28 Dec ruling).
-- Gives winter weather draws a bounded chance of Heavy Fog instead of always rolling Blizzard,
-- matching stock's declared WEATHER_CHANCE_WINTER_FOG (0.25) while leaving winter storms unused.
return {
    winter_months = {
        [12] = true,
        [1] = true,
        [2] = true,
    },
    default_fog_chance = 0.25,
    blizzard = 'STRATEGIC_REGION_EFFECT_BLIZZARD',
    heavy_fog = 'STRATEGIC_REGION_EFFECT_HEAVY_FOG',
    heavy_storms = 'STRATEGIC_REGION_EFFECT_HEAVY_STORMS',
    allow_winter_storm = false,
}
