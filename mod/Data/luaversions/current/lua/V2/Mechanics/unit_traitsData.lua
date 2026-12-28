-- Data tables for V2 unit capability introspection and stock non-introspectable traits.
-- Layer 1 (live engine state/attribute reads) always runs first in `AI/V2_Strategies/V2_AI_UnitTraits.lua`.
-- This file holds ONLY traits that stock Lua APIs cannot read directly (passive XML
-- EffectGenerators, tank cannon-vs-MG weapon roles, and documented feature toggles for A/B).
-- Unknown modded units default safely from live engine reads; third-party mods can extend
-- this table at runtime via `V2_RegisterUnitTraits(entries)` without editing core files.

---@class V2UnitTraitSpec
---@field role? 'infantry'|'tank'|'artillery'|'support'
---@field class? 'line'|'assault'|'fire_support'|'wire_clear'|'sniper'|'tank'|'artillery'|'support'
---@field wave_slot? 'lead_wire'|'lead_assault'|'main'|'overwatch'|'reserve_trench'
---@field tags? table<string, boolean>
---@field min_range? number
---@field speed? number
---@field override_tracked? boolean

---@class V2UnitStateRoleSpec
---@field state string
---@field role 'infantry'|'tank'|'artillery'|'support'
---@field tags? table<string, boolean>
---@field wave_slot? string

---@class V2UnitTraitsConfig
---@field features table<string, boolean>
---@field stock_traits table<string, V2UnitTraitSpec>
---@field tracked_roles table<string, 'infantry'|'tank'|'artillery'|'support'>
---@field role_patterns { role: 'infantry'|'tank'|'artillery'|'support', needles: string[] }[]
---@field state_roles V2UnitStateRoleSpec[]

---@type V2UnitTraitsConfig
return {
    -- Per-behavior toggles so offline paired A/B can validate each behavior alone and together.
    features = {
        live_firing_range = true,
        flak_overwatch = true,
        sniper_overwatch = false,
        fire_support_overwatch = true,
        pioneer_lead_wire = true,
        storm_lead_assault = true,
        australian_trench_hold = true,
        canadian_smoke_wave = true,
        tank_target_split = true,
    },

    -- Live `PGGame.Is_Object_In_State` role & capability signals verified against all 82 stock
    -- `COMPANY_*` entries in `Company_Objects.xml`.
    -- NOTE: `SpecialUnit` is NEVER listed here (carried by 51 tanks/guns/aircraft and 0 infantry).
    -- NOTE: `Veteran` is NEVER listed here (misses German_Elite and Jaeger_Elite; use `AR_TYPE_ELITE_INFANTRY`).
    state_roles = {
        {
            state = 'AR_TYPE_TANK_SPECIAL',
            role = 'tank',
            wave_slot = 'overwatch',
            tags = { flak_aa = true, overwatch = true },
        },
        { state = 'AR_TYPE_TANK_HEAVY', role = 'tank', tags = { wire_crusher = true, armor_aura = true } },
        { state = 'AR_TYPE_TANK_LIGHT', role = 'tank', tags = { wire_crusher = true, armor_aura = true } },
        { state = 'AR_TYPE_ARTILLERY_HEAVY', role = 'artillery', tags = { heavy_arty = true } },
        { state = 'AR_TYPE_ARTILLERY_LIGHT', role = 'artillery', tags = { light_arty = true } },
        { state = 'AR_TYPE_AIRCRAFT', role = 'support', tags = { aircraft = true } },
        { state = 'AirPatrolCompany', role = 'support', tags = { aircraft = true } },
        { state = 'ScoreTrackAircraft', role = 'support', tags = { aircraft = true } },
        { state = 'AR_TYPE_ELITE_INFANTRY', role = 'infantry', tags = { sniper_capable = true } },
        { state = 'AR_TYPE_CONSCRIPT_INFANTRY', role = 'infantry', tags = { conscript = true } },
        { state = 'AR_TYPE_INFANTRY', role = 'infantry' },
    },

    tracked_roles = {
        TANK = 'tank',
        TANK_LIGHT = 'tank',
        ARTILLERY = 'artillery',
        ARTILLERY_HEAVY = 'artillery',
        ARTILLERY_LIGHT = 'artillery',
        TRENCH_ARTILLERY_HEAVY = 'artillery',
        INFANTRY = 'infantry',
        INFANTRY_STORMTROOPER = 'infantry',
    },

    -- Pattern fallback checked BEFORE default-to-infantry so the 17 stock companies lacking
    -- `AR_TYPE_*` (2 Siege Artillery + 15 mission aircraft) and modded tanks/guns/aircraft
    -- can never receive an infantry slot.
    role_patterns = {
        {
            role = 'support',
            needles = { 'BALLOON', 'AIRCRAFT', 'BOMBER', 'FIGHTER', 'RECON', 'SUPPLY', 'SUPPORT' },
        },
        { role = 'infantry', needles = { 'ANTITANK', 'ANTI_TANK' } },
        {
            role = 'tank',
            needles = {
                'TANK',
                'ARMOR',
                'VEHICLE',
                'MK1',
                'MK4',
                'MK5',
                'A7V',
                'WHIPPET',
                'FT17',
                'FT_17',
                'STCHAMOND',
                'FLAKPANZER',
                'STURMPANZER',
            },
        },
        { role = 'artillery', needles = { '_ARTY_', 'ARTILLERY', 'HOWITZER', 'FIELD_GUN', 'MORTAR', 'SIEGE' } },
        {
            role = 'infantry',
            needles = {
                'INF',
                'PIONEER',
                'JAEGER',
                'STORM',
                'RAIDER',
                'GRENADIER',
                'RIFLE',
                'GUARD',
                'CORPS',
                'FLAME',
            },
        },
    },

    -- Stock non-introspectable traits keyed by uppercase ObjectType name (verified from stock XML).
    stock_traits = {
        -- Wire-clearing infantry (Bavarian_Pioneer_Destroy_Wire_Effect_Generator: 400 u aura, 15 dmg)
        COMPANY_INFANTRY_PIONEER = {
            role = 'infantry',
            class = 'wire_clear',
            wave_slot = 'lead_wire',
            tags = { wire_cutter = true },
        },

        -- Trench-assault specialists (high trench melee DPS + zero trench-melee morale loss)
        COMPANY_INFANTRY_GERMAN_STORMTROOPER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_GERMAN_GRENADIER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_BRITISH_RAIDER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_FRENCH_RAIDER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_AMERICAN_RAIDER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_CANADIAN_RAIDER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true, smoke_screen = true },
        },
        COMPANY_INFANTRY_INDIAN_RAIDER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_INDIAN = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true },
        },
        COMPANY_INFANTRY_BRITISH_FLAMETHROWER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true, flamethrower = true },
        },
        COMPANY_INFANTRY_FRENCH_FLAMETHROWER = {
            role = 'infantry',
            class = 'assault',
            wave_slot = 'lead_assault',
            tags = { storm = true, morale_hold = true, flamethrower = true },
        },

        -- Nationality & specialist infantry passives
        COMPANY_INFANTRY_AUSTRALIAN = {
            role = 'infantry',
            class = 'line',
            wave_slot = 'reserve_trench',
            tags = { trench_arty_resist = true },
        },
        COMPANY_INFANTRY_CANADIAN = {
            role = 'infantry',
            class = 'line',
            wave_slot = 'main',
            tags = { smoke_screen = true },
        },
        COMPANY_INFANTRY_AFRICAN = {
            role = 'infantry',
            class = 'line',
            wave_slot = 'main',
            tags = { open_resist = true },
        },
        COMPANY_INFANTRY_BAVARIAN = {
            role = 'infantry',
            class = 'line',
            wave_slot = 'main',
            tags = { weather_immune = true },
        },
        COMPANY_INFANTRY_COLONIAL_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true, colonial_aura = true },
        },
        COMPANY_INFANTRY_JAEGER_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true, weather_immune = true },
        },
        COMPANY_INFANTRY_BRITISH_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true },
        },
        COMPANY_INFANTRY_GERMAN_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true },
        },
        COMPANY_INFANTRY_FRENCH_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true },
        },
        COMPANY_INFANTRY_AMERICAN_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true },
        },
        COMPANY_INFANTRY_LEGION_ELITE = {
            role = 'infantry',
            class = 'sniper',
            wave_slot = 'main',
            tags = { sniper_capable = true },
        },

        -- Tank weapon & role splits (verified from Objects/Units/*/Unit_VEH_Tank_*.xml)
        COMPANY_TANK_GERMAN_FLAKPANZERA7V = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'overwatch',
            tags = { flak_aa = true, overwatch = true, wire_crusher = false, armor_aura = false },
            override_tracked = true,
        },
        COMPANY_TANK_BRITISH_M1 = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_BRITISH_M4 = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_M1 = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_M4 = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_FRENCH_HEAVY = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, suppression = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_FRENCH_FT = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_AMERICAN_FT = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_LIGHT_C = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_armor = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_BRITISH_M1_F = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_BRITISH_M4_F = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_M4_F = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_BRITISH_WHIPPET = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_FRENCH_FT_M = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_AMERICAN_FT_M = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
        COMPANY_TANK_GERMAN_LIGHT_MG = {
            role = 'tank',
            class = 'tank',
            wave_slot = 'main',
            tags = { anti_infantry = true, wire_crusher = true, armor_aura = true },
        },
    },
}
